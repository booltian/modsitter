package modsitter.mixin;

import org.lwjgl.sdl.SDLMouse;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** The game moves the real pointer to the middle of its window each time a screen opens, also when the window is hidden. Not here. */
@Mixin(SDLMouse.class)
abstract class QuietMouse {
	@Inject(method = {"SDL_SetWindowRelativeMouseMode", "SDL_WarpMouseGlobal", "SDL_CaptureMouse"}, at = @At("HEAD"), cancellable = true)
	private static void modsitter$letGo(CallbackInfoReturnable<Boolean> done) {
		done.setReturnValue(true);
	}

	@Inject(method = "SDL_WarpMouseInWindow", at = @At("HEAD"), cancellable = true)
	private static void modsitter$leaveItThere(CallbackInfo done) {
		done.cancel();
	}
}
