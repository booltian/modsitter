package modsitter;

import java.util.List;
import java.util.Set;
import java.util.concurrent.locks.LockSupport;

import org.objectweb.asm.tree.ClassNode;
import org.spongepowered.asm.mixin.extensibility.IMixinConfigPlugin;
import org.spongepowered.asm.mixin.extensibility.IMixinInfo;

/** Without this somebody who leaves modsitter.jar in the mods folder would have an invisible game: it only works when Modsitter.bat started the game. */
public final class OnlyWhenStarted implements IMixinConfigPlugin {
	private static final boolean STARTED = System.getProperty("modsitter") != null;

	@Override
	public void onLoad(String mixinPackage) {
		// Nobody sees a hidden game that was left alone: when Modsitter's window is closed, the game ends too.
		// ProcessHandle.onExit() can't do this: its thread has too small a stack for -XX:StackShadowPages=32 and never says a word.
		if (STARTED) ProcessHandle.current().parent().ifPresentOrElse(sitter -> Thread.ofPlatform().daemon().name("Modsitter").start(() -> {
			while (sitter.isAlive()) LockSupport.parkNanos(500_000_000);
			Runtime.getRuntime().halt(1);
		}), () -> Runtime.getRuntime().halt(1));
	}

	@Override
	public boolean shouldApplyMixin(String target, String mixin) {
		// Without tests Fabric's class isn't there, and the log would begin with a warning that looks like a broken mod.
		return STARTED && (!mixin.endsWith(".TestsDone") || "gametest".equals(System.getProperty("modsitter")));
	}

	@Override
	public String getRefMapperConfig() {
		return null;
	}

	@Override
	public void acceptTargets(Set<String> mine, Set<String> others) {
	}

	@Override
	public List<String> getMixins() {
		return null;
	}

	@Override
	public void preApply(String target, ClassNode node, String mixin, IMixinInfo info) {
	}

	@Override
	public void postApply(String target, ClassNode node, String mixin, IMixinInfo info) {
	}
}
