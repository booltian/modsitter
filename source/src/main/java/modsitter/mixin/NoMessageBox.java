package modsitter.mixin;

import org.lwjgl.sdl.SDLMessageBox;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** A message box would wait on the screen for a click. Its text goes into the log. */
@Mixin(SDLMessageBox.class)
abstract class NoMessageBox {
	@Inject(method = "SDL_ShowSimpleMessageBox(ILjava/lang/CharSequence;Ljava/lang/CharSequence;J)Z", at = @At("HEAD"), cancellable = true)
	private static void modsitter$write(int kind, CharSequence title, CharSequence text, long window, CallbackInfoReturnable<Boolean> done) {
		System.out.println("[modsitter] note: the game wanted to show a message: " + title + ": " + text);
		done.setReturnValue(true);
	}

	@Inject(method = {"SDL_ShowSimpleMessageBox(ILjava/nio/ByteBuffer;Ljava/nio/ByteBuffer;J)Z", "SDL_ShowMessageBox"}, at = @At("HEAD"), cancellable = true)
	private static void modsitter$skip(CallbackInfoReturnable<Boolean> done) {
		System.out.println("[modsitter] note: the game wanted to show a message");
		done.setReturnValue(true);
	}
}
