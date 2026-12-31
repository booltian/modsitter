package modsitter.mixin;

import modsitter.Play;

import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.Pseudo;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyVariable;

/** Fabric's game tests don't say when they are over, and a game that is closed too early can end with code 0 as well. The class is only there when somebody brings tests. */
@Pseudo
@Mixin(targets = "net.fabricmc.fabric.impl.client.gametest.threading.ThreadingImpl")
abstract class TestsDone {
	@ModifyVariable(method = "runTestThread", at = @At("HEAD"), argsOnly = true)
	private static Runnable modsitter$sayWhenDone(Runnable tests) {
		return Play.untilDone(tests);
	}
}
