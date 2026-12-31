package modsitter.mixin;

import com.mojang.blaze3d.platform.Window;
import org.lwjgl.sdl.SDLVideo;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.ModifyArg;

/** The window is made hidden, so it never flashes up. The game still draws everything, that is why pictures work. */
@Mixin(Window.class)
abstract class HiddenWindow {
	@ModifyArg(method = "createWindow", at = @At(value = "INVOKE",
			target = "Lcom/mojang/renderpearl/api/device/GpuBackend;createWindow(Ljava/lang/String;IIJ)J"), index = 3)
	private long modsitter$hide(long flags) {
		return flags | SDLVideo.SDL_WINDOW_HIDDEN;
	}
}
