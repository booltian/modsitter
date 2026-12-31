package modsitter.mixin;

import org.lwjgl.sdl.SDLMisc;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** A link that the hidden game follows would open in your browser. */
@Mixin(SDLMisc.class)
abstract class NoBrowser {
	@Inject(method = "nSDL_OpenURL", at = @At("HEAD"), cancellable = true)
	private static void modsitter$stay(CallbackInfoReturnable<Boolean> done) {
		System.out.println("[modsitter] note: the game wanted to open a page in the browser");
		done.setReturnValue(true);
	}
}
