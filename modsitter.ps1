<#
Modsitter plays a finished Fabric mod in the real game while you go on using your PC: no window, no sound, the mouse stays yours.
It watches the game from outside and stops it at once if it shows a window, moves the pointer or opens a connection.

    .\modsitter.ps1 mymod.jar fabric-api.jar                 starts the game, makes a survival world, closes it, opens it again
    .\modsitter.ps1 mymod.jar fabric-api.jar -Seconds 60     plays longer in the world
    .\modsitter.ps1 folder-with-mods -Memory 6               for many mods: 6 GB instead of 3
    .\modsitter.ps1 voicechat.jar -Ports                      the mods may open a port, for calls between players for example
    .\modsitter.ps1 -Test                                    checks Modsitter itself, without a game

Tests written with Fabric's client gametest or for Minecheck are run in place of the usual check: see README.md.
Exit code: 0 passed, 1 failed, 2 it could not start.
#>
param(
	[Parameter(Position = 0, ValueFromRemainingArguments = $true)][string[]]$Files,
	[int]$Seconds = 10,
	[int]$Minutes = 10,
	[int]$Memory = 3,
	[string]$Minecraft,
	[switch]$Ports,
	[switch]$Test
)
$ErrorActionPreference = 'Stop'
$version = '26.3'
$losses = 'Failed to (save|load|store|read) (entity )?chunk |Exception stopping the server|Failed to (save|load) (level|player data|world data|data for block entity) |Error loading saved data'
$here = $PSScriptRoot
trap { Write-Host "Modsitter itself has a problem: $_" -ForegroundColor Yellow; exit 2 }
Add-Type -AssemblyName System.IO.Compression.FileSystem

# The part that watches. It is C# because it has to ask Windows ten times a second.
Add-Type -TypeDefinition @'
using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class Sitter {
	delegate bool Each(IntPtr window, IntPtr nothing);
	[StructLayout(LayoutKind.Sequential)] struct Point { public int X, Y; }
	[StructLayout(LayoutKind.Sequential)] struct Rect { public int Left, Top, Right, Bottom; }
	[StructLayout(LayoutKind.Sequential)] struct Input { public uint Size, Time; }
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Entry {
		public uint Size, Usage, Pid; public IntPtr Heap; public uint Module, Threads, Parent; public int Priority; public uint Flags;
		[MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name;
	}
	[DllImport("user32.dll")] static extern bool EnumWindows(Each each, IntPtr nothing);
	[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
	[DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
	[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
	[DllImport("user32.dll")] static extern bool GetCursorPos(out Point place);
	[DllImport("user32.dll")] static extern bool GetClipCursor(out Rect cage);
	[DllImport("user32.dll")] static extern int GetSystemMetrics(int which);
	[DllImport("user32.dll")] static extern bool GetLastInputInfo(ref Input last);
	[DllImport("kernel32.dll")] static extern uint GetTickCount();
	[DllImport("kernel32.dll")] static extern uint SetErrorMode(uint mode);
	[DllImport("kernel32.dll")] static extern IntPtr CreateToolhelp32Snapshot(uint what, uint pid);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr snapshot, ref Entry entry);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr snapshot, ref Entry entry);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);

	public static readonly ConcurrentQueue<string> Said = new ConcurrentQueue<string>();
	static StreamWriter log;
	static int looks;
	static Point place;
	static bool known;
	static uint lastLook;
	static HashSet<uint> mine, before;
	static List<string> connections = new List<string>();
	static Thread watcher;
	public static bool Ports;
	static string stopped;

	public static Process Start(string java, string arguments, string folder, Hashtable environment, string logFile, double minutes) {
		// Windows' own boxes about a crash stay away. The game takes this over from us.
		SetErrorMode(3);
		log = new StreamWriter(logFile, false, new UTF8Encoding(false));
		log.AutoFlush = true;
		var info = new ProcessStartInfo(java, arguments);
		info.WorkingDirectory = folder;
		info.UseShellExecute = false;
		info.CreateNoWindow = true;
		info.RedirectStandardOutput = info.RedirectStandardError = true;
		foreach (DictionaryEntry one in environment) info.EnvironmentVariables[(string) one.Key] = (string) one.Value;
		before = new HashSet<uint>(Parents().Keys);
		known = GetCursorPos(out place);
		lastLook = GetTickCount();
		var game = new Process();
		game.StartInfo = info;
		game.OutputDataReceived += Write;
		game.ErrorDataReceived += Write;
		game.Start();
		game.BeginOutputReadLine();
		game.BeginErrorReadLine();
		mine = new HashSet<uint> { (uint) game.Id };
		// In a thread of its own: a click into a console window holds up everything that wants to write there.
		watcher = new Thread(delegate() { Watch(game, minutes); });
		watcher.IsBackground = true;
		watcher.Start();
		return game;
	}

	static void Watch(Process game, double minutes) {
		var time = Stopwatch.StartNew();
		string why = null;
		try {
			while (why == null && !game.WaitForExit(100)) {
				why = Look(game.Id);
				if (why == null && time.Elapsed.TotalMinutes > minutes) why = "it was not done after " + Math.Round(minutes) + " minutes";
			}
		} catch (Exception problem) {
			why = "it could not be watched any more: " + problem.Message;
		}
		stopped = why;
		Stop(game);
	}

	/// Waits for the end of the watching. Why the game was stopped, or null if it ended by itself.
	public static string Why() {
		watcher.Join();
		return stopped;
	}

	static void Write(object sender, DataReceivedEventArgs line) {
		if (line.Data == null) return;
		lock (log) log.WriteLine(line.Data);
		int at = line.Data.IndexOf("[modsitter] ");
		if (at >= 0) Said.Enqueue(line.Data.Substring(at + 12));
	}

	static Dictionary<uint, uint> Parents() {
		var found = new Dictionary<uint, uint>();
		var one = new Entry();
		one.Size = (uint) Marshal.SizeOf(typeof(Entry));
		IntPtr snapshot = CreateToolhelp32Snapshot(2, 0);
		for (bool more = Process32FirstW(snapshot, ref one); more; more = Process32NextW(snapshot, ref one)) found[one.Pid] = one.Parent;
		CloseHandle(snapshot);
		return found;
	}

	/// The game and every program it started. Not one that was there before: Windows uses the numbers of ended programs again, also as somebody's parent.
	public static HashSet<uint> Family(uint pid, Dictionary<uint, uint> parents, HashSet<uint> before) {
		var family = new HashSet<uint> { pid };
		for (int size = 0; family.Count > size; ) {
			size = family.Count;
			foreach (var one in parents) if (!before.Contains(one.Key) && family.Contains(one.Value)) family.Add(one.Key);
		}
		return family;
	}

	static uint Owner(IntPtr window) {
		uint pid;
		GetWindowThreadProcessId(window, out pid);
		return pid;
	}

	/// The connections of these programs that leave the PC, and the ports they open to it: Windows would ask about those in the middle of the screen.
	public static List<string> Outside(string netstat, HashSet<uint> mine) {
		var found = new List<string>();
		foreach (string line in netstat.Split('\n')) {
			string[] row = line.Split(new[] { ' ', '\t', '\r' }, StringSplitOptions.RemoveEmptyEntries);
			uint pid;
			if (row.Length < 4 || (row[0] != "TCP" && row[0] != "UDP") || !uint.TryParse(row[row.Length - 1], out pid) || !mine.Contains(pid)) continue;
			bool port = row[2] == "0.0.0.0:0" || row[2] == "[::]:0" || row[2] == "*:*";
			string end = port ? row[1] : row[2];
			if (!end.StartsWith("127.") && !end.StartsWith("[::1]:")) found.Add(port ? "port " + end : end);
		}
		return found;
	}

	/// What is wrong, or null. "idle" is how many milliseconds ago somebody touched the mouse or the keyboard, "gap" how long the last look is ago.
	public static string Wrong(bool visible, bool front, bool moved, uint idle, uint gap, bool caged, List<string> connections) {
		if (visible) return "a window of it was on the screen";
		if (front) return "it came to the front";
		// A caged pointer belongs to a game that you play yourself: that one moves it all the time.
		if (moved && idle > gap + 50 && !caged) return "the pointer moved, but nobody had touched the mouse for " + idle + " ms";
		string outside = connections.Find(delegate(string one) { return !one.StartsWith("port "); });
		if (outside != null) return "it opened a connection to " + outside;
		if (connections.Count > 0) return "it opened the " + connections[0] + ". Windows may ask you about its firewall because of that. If you don't mind, start Modsitter with -Ports";
		return null;
	}

	public static string Look(int pid) {
		if (looks++ % 20 == 0) {
			mine = Family((uint) pid, Parents(), before);
			var info = new ProcessStartInfo("netstat", "-ano");
			info.UseShellExecute = false;
			info.CreateNoWindow = info.RedirectStandardOutput = true;
			using (var netstat = Process.Start(info)) connections = Outside(netstat.StandardOutput.ReadToEnd(), mine);
			if (Ports) connections.RemoveAll(delegate(string one) { return one.StartsWith("port "); });
		}
		bool visible = false;
		EnumWindows(delegate(IntPtr window, IntPtr nothing) {
			if (IsWindowVisible(window) && mine.Contains(Owner(window))) visible = true;
			return !visible;
		}, IntPtr.Zero);
		var was = place;
		var input = new Input();
		input.Size = 8;
		Rect cage;
		// Windows doesn't tell the place while it asks for the administrator or is locked.
		bool moved = known;
		known = GetCursorPos(out place);
		moved &= known && (place.X != was.X || place.Y != was.Y);
		GetLastInputInfo(ref input);
		GetClipCursor(out cage);
		uint now = GetTickCount(), gap = now - lastLook;
		lastLook = now;
		bool caged = cage.Right - cage.Left < GetSystemMetrics(78) || cage.Bottom - cage.Top < GetSystemMetrics(79);
		return Wrong(visible, mine.Contains(Owner(GetForegroundWindow())), moved, now - input.Time, gap, caged, connections);
	}

	public static void Stop(Process game) {
		foreach (uint pid in Family((uint) game.Id, Parents(), before)) try { Process.GetProcessById((int) pid).Kill(); } catch (Exception) { }
	}

	public static int Looks() {
		return looks;
	}
}
'@

function Stop-Here($text) {
	Write-Host $text -ForegroundColor Yellow
	exit 2
}

function Test-Modsitter {
	function Assert($good, $what) { if (!$good) { throw "wrong: $what" } }
	$none = New-Object 'Collections.Generic.List[string]'
	$some = New-Object 'Collections.Generic.List[string]'; $some.Add('1.2.3.4:443')
	Assert ($null -eq [Sitter]::Wrong($false, $false, $false, 900, 100, $false, $none)) 'nothing happens'
	Assert ($null -eq [Sitter]::Wrong($false, $false, $true, 0, 100, $false, $none)) 'your own hand'
	Assert ($null -eq [Sitter]::Wrong($false, $false, $true, 250, 400, $false, $none)) 'your own hand, during a slow look'
	Assert ($null -eq [Sitter]::Wrong($false, $false, $true, 900, 100, $true, $none)) 'a game that you play yourself'
	Assert ([Sitter]::Wrong($true, $false, $false, 0, 100, $false, $none)) 'a window'
	Assert ([Sitter]::Wrong($false, $true, $false, 0, 100, $false, $none)) 'in front'
	Assert ([Sitter]::Wrong($false, $false, $true, 900, 100, $false, $none)) 'the pointer'
	$some.Insert(0, 'port 0.0.0.0:80')
	Assert ([Sitter]::Wrong($false, $false, $false, 0, 100, $false, $some) -like '*connection to 1.2.3.4:443') 'a connection'
	$some.RemoveAt(1)
	Assert ([Sitter]::Wrong($false, $false, $false, 0, 100, $false, $some) -like '*the port 0.0.0.0:80.*-Ports') 'a port'
	$mine = New-Object 'Collections.Generic.HashSet[uint32]'; [void]$mine.Add(7)
	$lines = "  TCP  0.0.0.0:80  0.0.0.0:0  LISTENING  7`n  TCP  10.0.0.2:5  1.2.3.4:443  SYN_SENT  7`n  TCP  10.0.0.2:6  1.2.3.4:80  ESTABLISHED  8`n" +
		"  UDP  0.0.0.0:9  *:*  7`n  TCP  127.0.0.1:3  127.0.0.1:4  ESTABLISHED  7`n  UDP  127.0.0.1:3  *:*  7"
	Assert (([Sitter]::Outside($lines, $mine) -join ' ') -eq 'port 0.0.0.0:80 1.2.3.4:443 port 0.0.0.0:9') 'connections'
	$parents = New-Object 'Collections.Generic.Dictionary[uint32,uint32]'; $parents[2] = 1; $parents[3] = 2; $parents[4] = 9; $parents[5] = 1
	$old = New-Object 'Collections.Generic.HashSet[uint32]'; [void]$old.Add(5)
	Assert (([Sitter]::Family(1, $parents, $old) -join ' ') -eq '1 2 3') 'the programs of the game'
	Assert (Test-Rules $null) 'no rules'
	Assert (Test-Rules @([pscustomobject]@{action = 'allow'; os = [pscustomobject]@{name = 'windows'}})) 'for Windows'
	Assert (!(Test-Rules @([pscustomobject]@{action = 'allow'; os = [pscustomobject]@{name = 'linux'}}))) 'for Linux'
	Assert ((Get-LibraryPath 'org.lwjgl:lwjgl:3.4.3:natives-windows') -eq 'org\lwjgl\lwjgl\3.4.3\lwjgl-3.4.3-natives-windows.jar') 'a library'
	Assert ('Failed to save chunk 3,4' -match $losses -and 'Failed to load data for block entity a:b' -match $losses -and 'Failed to load texture' -notmatch $losses) 'a lost part of the world'
	Write-Host 'Modsitter itself is all right.' -ForegroundColor Green
}

function Read-Json($path) {
	[IO.File]::ReadAllText($path) | ConvertFrom-Json
}

# The launchers write down which libraries are for which system. The last rule that fits counts.
function Test-Rules($rules) {
	if (!$rules) { return $true }
	$allowed = $false
	foreach ($rule in $rules) {
		if ($rule.features -or $rule.os.arch) { continue }
		if (!$rule.os.name -or $rule.os.name -in 'windows', 'windows-x86_64') { $allowed = $rule.action -eq 'allow' }
	}
	$allowed
}

function Get-LibraryPath($name) {
	$part = $name.Split(':')
	$end = if ($part.Count -gt 3) { '-' + $part[3] }
	($part[0] -replace '\.', '\') + "\$($part[1])\$($part[2])\$($part[1])-$($part[2])$end.jar"
}

# Fabric's libraries come first: a library that both lists have is only taken once.
function Get-ClassPath($root, $libraries) {
	$seen = @{}
	foreach ($library in $libraries) {
		if (!(Test-Rules $library.rules)) { continue }
		$part = $library.name.Split(':')
		$key = $part[0], $part[1], $part[3] -join ':'
		if (!$seen[$key]) { $seen[$key] = $true; Join-Path "$root\libraries" (Get-LibraryPath $library.name) }
	}
}

# Minecraft as a launcher has put it on this PC. Modsitter only reads there.
function Find-Minecraft {
	$found = @()
	$official = if ($Minecraft) { $Minecraft } else { "$env:APPDATA\.minecraft" }
	$fabric = Get-ChildItem "$official\versions" -Directory -Filter "fabric-loader-*-$version" -ErrorAction SilentlyContinue |
		Sort-Object { [version](($_.Name -split '-')[2] -replace '\+.*') } | Select-Object -Last 1
	if ($fabric -and (Test-Path "$official\versions\$version\$version.json")) {
		$loader = Read-Json "$($fabric.FullName)\$($fabric.Name).json"
		$game = Read-Json "$official\versions\$version\$version.json"
		# The launcher keeps the game itself in the folder of Fabric.
		$jar = "$official\versions\$version\$version.jar", "$($fabric.FullName)\$($fabric.Name).jar" | Sort-Object { !(Test-Path -LiteralPath $_) } | Select-Object -First 1
		$found += @{Name = 'the Minecraft Launcher'; Main = $loader.mainClass; Assets = "$official\assets"; Index = $game.assetIndex.id; Java = $game.javaVersion.component
			ClassPath = @(Get-ClassPath $official (@($loader.libraries) + $game.libraries)) + $jar}
	}
	$prism = if ($Minecraft) { $Minecraft } else { "$env:APPDATA\PrismLauncher" }
	$fabric = Get-ChildItem "$prism\meta\net.fabricmc.fabric-loader" -Filter '*.json' -ErrorAction SilentlyContinue | Where-Object BaseName -Match '^\d' |
		Sort-Object { [version]($_.BaseName -replace '\+.*') } | Select-Object -Last 1
	if ($fabric -and (Test-Path "$prism\meta\net.minecraft\$version.json")) {
		$loader = Read-Json $fabric.FullName
		$game = Read-Json "$prism\meta\net.minecraft\$version.json"
		$lwjgl = "$prism\meta\org.lwjgl3\$(($game.requires | Where-Object uid -EQ 'org.lwjgl3').suggests).json"
		$more = if (Test-Path $lwjgl) { (Read-Json $lwjgl).libraries }
		$found += @{Name = 'Prism Launcher'; Main = $loader.mainClass; Assets = "$prism\assets"; Index = $game.assetIndex.id; Java = $game.compatibleJavaName
			ClassPath = @(Get-ClassPath $prism (@($loader.libraries) + $game.libraries + $more + $game.mainJar))}
	}
	if (!$found -and $Minecraft) { Stop-Here "There is no Minecraft $version with Fabric in $Minecraft" }
	if (!$found) {
		Stop-Here "Modsitter needs Minecraft $version with Fabric, from the Minecraft Launcher or Prism Launcher, and did not find it.`nInstall Fabric for $version (https://fabricmc.net/use), start it once, close it, and try again."
	}
	foreach ($one in $found) {
		$one.Missing = @($one.ClassPath | Where-Object { !(Test-Path -LiteralPath $_) })
		if (!(Test-Path "$($one.Assets)\indexes\$($one.Index).json")) { $one.Missing += "$($one.Assets)\indexes\$($one.Index).json" }
		if (!$one.Missing) { return $one }
	}
	Stop-Here "Minecraft $version with Fabric is there in $($found[0].Name), but not complete ($($found[0].Missing.Count) files are missing, for example $(Split-Path $found[0].Missing[0] -Leaf)).`nStart it once, wait for the title screen, close it, and try again."
}

function Find-Java($name) {
	$places = @("$Minecraft\runtime", "$env:APPDATA\.minecraft\runtime", "$env:LOCALAPPDATA\Packages\Microsoft.4297127D64EC6_8wekyb3d8bbwe\LocalCache\Local\runtime",
		"${env:ProgramFiles(x86)}\Minecraft Launcher\runtime" | ForEach-Object { "$_\$name\windows-x64\$name\bin\java.exe" })
	$places += "$Minecraft\java\$name\bin\java.exe", "$env:APPDATA\PrismLauncher\java\$name\bin\java.exe"
	if ($env:JAVA_HOME -and (Test-Path "$env:JAVA_HOME\release") -and (Get-Content "$env:JAVA_HOME\release" -Raw) -match 'JAVA_VERSION="25') { $places += "$env:JAVA_HOME\bin\java.exe" }
	$java = $places | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
	if (!$java) { Stop-Here "Modsitter did not find the Java that Minecraft $version comes with. Start $version once in your launcher, close it, and try again.`nIf your launcher uses a Java of your own: set JAVA_HOME to the folder of a Java 25." }
	$java
}

# What a mod file says about itself.
function Read-Mod($jar) {
	try { $zip = [IO.Compression.ZipFile]::OpenRead($jar) } catch { Stop-Here "$(Split-Path $jar -Leaf) can't be read. Is it damaged, or not a .jar at all?" }
	try {
		$entry = $zip.GetEntry('fabric.mod.json')
		if (!$entry) { Stop-Here "$(Split-Path $jar -Leaf) is not a Fabric mod (there is no fabric.mod.json in it)." }
		$reader = New-Object IO.StreamReader $entry.Open()
		try { $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Close() }
	} finally { $zip.Dispose() }
}

if ($Test) { Test-Modsitter; exit 0 }
if (!$Files) {
	Stop-Here "Drag your mod's .jar file onto Modsitter.bat, together with the mods that it needs (Fabric API, for example).`nTo see how it looks, drag example\visits-broken.jar onto it."
}
$jars = @(); $scripts = @()
foreach ($file in $Files) {
	if (!(Test-Path -LiteralPath $file)) { Stop-Here "There is no file $file`nIf there is a & or % in its path, move it to a folder with a simpler name." }
	foreach ($item in $(if (Test-Path -LiteralPath $file -PathType Container) { Get-ChildItem -LiteralPath $file -File } else { Get-Item -LiteralPath $file })) {
		if ($item.Name -match '-(sources|javadoc)\.jar$') { Write-Host "Left out: $($item.Name). It holds the mod's source code, not the mod."; continue }
		if ($item.Extension -eq '.jar') { $jars += $item.FullName } elseif ($item.Extension -eq '.lua') { $scripts += $item.FullName }
	}
}
if (!$jars) { Stop-Here 'There is no .jar file in what you gave me.' }
if ($scripts.Count -gt 1) { Stop-Here 'Modsitter plays one .lua script at a time.' }
$mods = @($jars | ForEach-Object { Read-Mod $_ })
$twice = @($mods.id | Group-Object | Where-Object Count -GT 1) + @($jars | Split-Path -Leaf | Group-Object | Where-Object Count -GT 1)
if ($twice) { Stop-Here "$($twice[0].Name) is there twice. Give me only the one that I should play." }
$tests = @($mods | Where-Object { $_.entrypoints.'fabric-client-gametest' })
if ($scripts -and $tests) { Stop-Here 'There is a .lua script and a mod with Fabric game tests. Give me one of them at a time.' }

$game = Find-Minecraft
$java = Find-Java $game.Java

# A folder of its own for every run. Your worlds, your settings and your mods folder are not touched.
# The game is one folder further in, because some mods look for settings in the game folders beside theirs.
$run = Join-Path $here ('runs\' + (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'))
for ($i = 2; Test-Path $run; $i++) { $run = ($run -replace '_\d+$') + "_$i" }
$folder = "$run\game"
New-Item -ItemType Directory -Force "$folder\mods", "$run\home", "$run\temp" | Out-Null
Copy-Item -LiteralPath $jars -Destination "$folder\mods"
Copy-Item -LiteralPath "$here\modsitter.jar" -Destination "$folder\mods"
[IO.File]::WriteAllLines("$folder\options.txt", @('version:5023', 'pauseOnLostFocus:false', 'fullscreen:false', 'onboardAccessibility:false', 'narrator:0', 'tutorialStep:none', 'maxFps:60'))
[IO.File]::WriteAllText("$run\home\hosts", "127.0.0.1 localhost`n")

$kind = 'check'; $extra = @()
if ($scripts) {
	$kind = 'minecheck'
	New-Item -ItemType Directory -Force "$folder\config\minecheck\scripts" | Out-Null
	Copy-Item -LiteralPath $scripts -Destination "$folder\config\minecheck\scripts"
	[IO.File]::WriteAllText("$folder\config\minecheck\config.json", '{"failMode":"exit","viewWindow":false,"muteAudio":true}')
	$extra = "-Dminecheck.script=$(Split-Path $scripts[0] -Leaf)"
} elseif ($tests) {
	$kind = 'gametest'
	$extra = '-Dfabric.client.gametest'
}

# -XX:StackShadowPages=32 is what Minecraft's own launcher does. Without it Java crashed in half of our starts.
$arguments = @("-Xmx${Memory}G", '-XX:StackShadowPages=32', '--enable-native-access=ALL-UNNAMED', '--add-exports', 'java.base/jdk.internal.misc=ALL-UNNAMED',
	"-Dmodsitter=$kind", "-Dmodsitter.seconds=$Seconds") + $extra + @(
	# No way to the internet: no name but localhost is known, and the only way out leads nowhere.
	"-Djdk.net.hosts.file=$run\home\hosts", '-DsocksProxyHost=127.0.0.1', '-DsocksProxyPort=9', "-Duser.home=$run\home",
	# In English, so that Fabric's messages about missing mods can be found in the log.
	'-Duser.language=en', '-Duser.country=US',
	'-Djava.awt.headless=true', '-Dfabric.noGui=true', '-cp', ($game.ClassPath -join ';'), $game.Main,
	'--username', 'Player', '--version', $version, '--gameDir', $folder, '--assetsDir', $game.Assets, '--assetIndex', $game.Index,
	'--uuid', '00000000-0000-0000-0000-000000000000', '--accessToken', '0', '--versionType', 'Modsitter', '--width', '1280', '--height', '720')
# In the character set of this PC, because Java reads the file that way. It matters when a user name has an accent in it.
$written = ($arguments | ForEach-Object { '"' + $_.Replace('\', '\\') + '"' }) -join "`n"
$bytes = [Text.Encoding]::Default.GetBytes($written)
# "!" and a slash is where Java thinks that the inside of a .jar begins.
if ([Text.Encoding]::Default.GetString($bytes) -ne $written -or $written.Contains('!\\')) {
	Stop-Here "Java can't handle some letters in one of these paths. Try Modsitter in a folder with a simple name, like C:\Modsitter.`n$here`n$($game.Assets)"
}
[IO.File]::WriteAllBytes("$run\arguments.txt", $bytes)
$environment = @{APPDATA = "$run\home"; LOCALAPPDATA = "$run\home"; TMP = "$run\temp"; TEMP = "$run\temp"; ALSOFT_DRIVERS = 'null'}

$names = ($mods | ForEach-Object { "$($_.id) $($_.version)" }) -join ', '
Write-Host "Modsitter plays $(if ($mods.Count -gt 10) { "$($mods.Count) mods" } else { $names }) in Minecraft $version from $($game.Name)."
Write-Host "You won't see or hear the game. Closing this window ends it.`n"
[Sitter]::Ports = $Ports
$started = Get-Date
$process = [Sitter]::Start($java, '"@' + "$run\arguments.txt" + '"', $folder, $environment, "$run\log.txt", ($Minutes + 2 * $Seconds / 60))
$done = $false; $line = $null; $said = @()
function Read-Said {
	while ([Sitter]::Said.TryDequeue([ref]$script:line)) {
		if ($script:line -eq 'done') { $script:done = $true; continue }
		$script:said += $script:line
		Write-Host "  $script:line"
	}
}
try {
	while (!$process.WaitForExit(100)) { Read-Said }
} finally {
	[Sitter]::Stop($process)
}
$why = [Sitter]::Why()
if ($why) { $why = "Modsitter stopped the game: $why" }
$process.WaitForExit()
Read-Said
$took = [int]((Get-Date) - $started).TotalSeconds

# What went wrong, from the most to the least telling place.
$details = @()
$crash = Get-ChildItem "$folder\crash-reports\*.txt" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
if (!$why) {
	$told = @($said | Where-Object { $_ -like 'FAILED: *' })
	if ($told) { $why = $told[0].Substring(8) }
	elseif ($process.ExitCode -in -1073741819, -1073740940, -1073740791) { $why = 'Java itself crashed. That can be bad luck: try once more' }
	elseif ($crash -or $process.ExitCode -ne 0) {
		$why = if ($crash) { 'the game crashed' } else { "the game ended by itself with exit code $($process.ExitCode)" }
		$last = $said | Where-Object { $_ -like 'ok: *' } | Select-Object -Last 1
		$why += if ($last) { ". The last thing that worked: $($last.Substring(4))" } elseif ($kind -eq 'check') { ' before it reached the title screen' }
	}
	elseif ($kind -ne 'minecheck' -and !$done) { $why = "the game closed before the $(if ($kind -eq 'check') { 'check was' } else { 'tests were' }) over" }
	elseif ($kind -eq 'minecheck') {
		$file = "$folder\config\minecheck\run-result.json"
		if (!(Test-Path $file)) { $why = 'Minecheck left no result' }
		else {
			$result = Read-Json $file
			$bad = @($result.expects | Where-Object { !$_.ok } | ForEach-Object { $_.name })
			if ($result.failed -or !$result.finished) { $why = "the script failed: $($result.failureMessage)" }
			elseif ($bad) { $why = "these did not come true: $($bad -join ', ')" }
			else { $said += "ok: $(@($result.expects).Count) expectations came true"; Write-Host "  $($said[-1])" }
		}
	}
}
# The game goes on when a part of a world is lost, and only writes it into the log.
$lost = @(Select-String -LiteralPath "$run\log.txt" -Pattern $losses | ForEach-Object { $_.Line -replace '^(\[[^\]]*\] ?)+:? ?' } | Select-Object -Unique -First 3)
if (!$why -and $lost) { $why = 'a part of the world was not saved or loaded'; $details += $lost }
if (!$why) {
	$absent = @($mods | Where-Object { !(Select-String -LiteralPath "$run\log.txt" -Pattern "^\s+- $([regex]::Escape($_.id)) " -Quiet) } | ForEach-Object { $_.id })
	if ($absent) { $why = "Fabric did not load $($absent -join ', '). Is it a mod for servers only?" }
}
if ($crash) { $details += Get-Content $crash.FullName | Where-Object { $_.Trim() } | Select-Object -Skip 1 | Where-Object { $_ -match '^(Description|Caused by|\S+(Exception|Error))' } | Select-Object -First 4 }
if ($why -and !$crash -and ![Sitter]::Why()) { $details += Get-Content "$run\log.txt" | Where-Object { $_ -match "^\s+- (Install|Replace|Remove|Mod '|Update)" -and $_ -notmatch ' recommends ' } | Select-Object -First 8 }
if ($why -and $kind -eq 'gametest') { $details += Select-String -Path "$run\log.txt" -Pattern 'gametests failed' -Context 0, 2 | ForEach-Object { $_.Context.PostContext } }
# The game also complains that it has no internet: that is never the reason.
if ($why -and !$details -and $process.ExitCode -ne 0 -and ![Sitter]::Why()) {
	$details += Get-Content "$run\log.txt" | Where-Object { $_ -match '^(Caused by: )?[\w.$]+(Exception|Error)\b' -and $_ -notmatch 'realms|authlib|SOCKS|UnknownHost' } | Select-Object -Unique -Last 3
}

$text = @("Mods: $names")
$text += $said
$text += if ($why) { "FAILED: $why" } else { 'PASSED' }
$text += $details
$text += "$took seconds, $([Sitter]::Looks()) looks from outside. Minecraft $version from $($game.Name)."
[IO.File]::WriteAllLines("$run\result.txt", [string[]]$text)
Write-Host ''
if ($why) { Write-Host "FAILED: $why" -ForegroundColor Red; $details | ForEach-Object { Write-Host "  $($_.Trim())" } }
else { Write-Host "PASSED in $took seconds." -ForegroundColor Green }
Write-Host "The log, the result and the pictures, if there are any: $run"
exit $(if ($why) { 1 } else { 0 })
