package modsitter;

import modsitter.mixin.BackupAnswer;
import modsitter.mixin.ConfirmAnswer;
import modsitter.mixin.CreateWorld;

import net.minecraft.client.Minecraft;
import net.minecraft.client.Screenshot;
import net.minecraft.client.gui.screens.BackupConfirmScreen;
import net.minecraft.client.gui.screens.ConfirmScreen;
import net.minecraft.client.gui.screens.Screen;
import net.minecraft.client.gui.screens.TitleScreen;
import net.minecraft.client.gui.screens.worldselection.CreateWorldScreen;
import net.minecraft.client.gui.screens.worldselection.WorldCreationUiState;
import net.minecraft.client.multiplayer.ClientLevel;

/**
 * The check that needs no test of your own: the game starts, a new survival world is made and played for a while, it is closed, it opens again.
 * Runs one small step per tick of the game. modsitter.ps1 reads the lines that start with [modsitter]; only "done" at the end counts as passed.
 */
public final class Play {
	private static final boolean ON = "check".equals(System.getProperty("modsitter"));
	private static final int SECONDS = Integer.getInteger("modsitter.seconds", 10);
	private static final int TOO_LONG = 3 * 60 * 20;
	private static final String WORLD = "Modsitter";

	private static int step, ticks, blocked, seen, since = -1;
	private static boolean busy;

	private Play() {
	}

	/** The game also ticks while it loads or saves a world, in the middle of one of our own steps. */
	public static void tick(Minecraft game) {
		if (!ON || busy) return;
		busy = true;
		try {
			play(game);
		} finally {
			busy = false;
		}
	}

	private static void play(Minecraft game) {
		// Loading may take long with many mods: that counts only for modsitter.ps1, which waits -Minutes.
		if (step < 8 && game.gui.overlay() == null && ++ticks > TOO_LONG) {
			fail(game, "nothing happened for three minutes, with this on the screen: " + name(game.gui.screen()));
			return;
		}
		switch (step) {
			case 0 -> {
				if (!title(game)) return;
				next("the game starts, up to the title screen");
				CreateWorldScreen.openFresh(game, () -> { });
			}
			case 1 -> {
				if (!(game.gui.screen() instanceof CreateWorldScreen screen)) return;
				screen.getUiState().setName(WORLD);
				screen.getUiState().setGameMode(WorldCreationUiState.SelectedGameMode.SURVIVAL);
				next(null);
				((CreateWorld) screen).modsitter$create();
			}
			case 2 -> playFor(game, "1-new-world", "a new survival world, played for " + SECONDS + " seconds");
			case 3, 6 -> {
				next(null);
				game.disconnectFromWorld(ClientLevel.DEFAULT_QUIT_MESSAGE);
			}
			case 4 -> {
				if (!title(game)) return;
				next("the world is saved and closed");
				game.createWorldOpenFlows().openWorld(WORLD, () -> fail(game, "the world can't be opened again"));
			}
			case 5 -> playFor(game, "2-opened-again", "the same world, opened again and played for " + SECONDS + " seconds");
			case 7 -> {
				if (!title(game)) return;
				next("closed again");
				say("done");
				game.stop();
			}
			default -> { }
		}
	}

	/** Fabric's own game tests: a test that fails throws, and then there is no "done". */
	public static Runnable untilDone(Runnable tests) {
		return () -> {
			tests.run();
			say("done");
		};
	}

	private static void playFor(Minecraft game, String picture, String what) {
		var server = game.getSingleplayerServer();
		// Only the game's own questions about the world. A question from a mod could be "Open our page in your browser?"
		if (game.level == null && game.gui.screen() instanceof ConfirmScreen question && question.getClass() == ConfirmScreen.class) {
			say("note: the game asked something before the world, answered with yes: " + question.getTitle().getString());
			((ConfirmAnswer) question).modsitter$callback().accept(true);
			return;
		}
		if (game.level == null && game.gui.screen() instanceof BackupConfirmScreen question) {
			say("note: the game asked something before the world, answered with yes, without a backup: " + question.getTitle().getString());
			((BackupAnswer) question).modsitter$onProceed().proceed(false, false);
			return;
		}
		if (server == null || game.level == null || game.player == null || game.gui.overlay() != null) return;
		if (game.gui.screen() != null) {
			// The game's own loading screen goes away by itself. One that stays belongs to a mod, a welcome for example.
			if (++blocked == 200) {
				say("note: this screen opened in the world and was closed: " + name(game.gui.screen()));
				game.gui.setScreen(null);
			}
			return;
		}
		// Counted in the world's own time: on a busy PC the player's side runs ahead of it.
		int now = server.getTickCount();
		if (since < 0) since = now;
		if (now != seen) ticks = 0;
		seen = now;
		if (now - since < SECONDS * 20) return;
		Screenshot.grab(game.gameDirectory, picture + ".png", game.gameRenderer.mainRenderTarget(), 1, saved -> { });
		next(what);
	}

	/** The title screen has stood still for three seconds. Mods sometimes put a screen of their own in front of it. */
	private static boolean title(Minecraft game) {
		if (game.level != null || game.gui.overlay() != null || game.gui.screen() == null) {
			blocked = 0;
			return false;
		}
		if (game.gui.screen() instanceof TitleScreen) {
			return ++since > 60;
		}
		if (++blocked == 200) {
			say("note: this screen stood in front of the title screen and was closed: " + name(game.gui.screen()));
			game.gui.setScreen(new TitleScreen());
		}
		return false;
	}

	private static void next(String done) {
		if (done != null) say("ok: " + done);
		step++;
		ticks = blocked = 0;
		since = -1;
	}

	private static void fail(Minecraft game, String why) {
		say("FAILED: " + why);
		step = 8;
		game.stop();
	}

	private static String name(Screen screen) {
		return screen == null ? "nothing" : screen.getClass().getName() + " \"" + screen.getTitle().getString() + "\"";
	}

	private static void say(String text) {
		System.out.println("[modsitter] " + text);
	}
}
