package modsitter.mixin;

import org.lwjgl.sdl.SDLVideo;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** No mod can show the hidden window, bring it to the front, or tie the mouse or the keyboard to it. */
@Mixin(SDLVideo.class)
abstract class QuietWindow {
	@Inject(method = {"SDL_ShowWindow", "SDL_RaiseWindow", "SDL_RestoreWindow", "SDL_MaximizeWindow", "SDL_FlashWindow", "SDL_SetWindowFullscreen",
			"SDL_SetWindowAlwaysOnTop", "SDL_SetWindowMouseGrab", "SDL_SetWindowKeyboardGrab"}, at = @At("HEAD"), cancellable = true)
	private static void modsitter$stayHidden(CallbackInfoReturnable<Boolean> done) {
		done.setReturnValue(true);
	}
}
