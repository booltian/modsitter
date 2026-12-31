package modsitter.mixin;

import org.lwjgl.sdl.SDLClipboard;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** What you have copied stays copied. */
@Mixin(SDLClipboard.class)
abstract class QuietClipboard {
	@Inject(method = {"nSDL_SetClipboardText", "nSDL_SetClipboardData"}, at = @At("HEAD"), cancellable = true)
	private static void modsitter$keep(CallbackInfoReturnable<Boolean> done) {
		done.setReturnValue(true);
	}
}
