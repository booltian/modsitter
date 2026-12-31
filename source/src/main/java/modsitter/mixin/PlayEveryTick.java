package modsitter.mixin;

import modsitter.Play;

import net.minecraft.client.Minecraft;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

@Mixin(Minecraft.class)
abstract class PlayEveryTick {
	@Inject(method = "tick", at = @At("TAIL"))
	private void modsitter$play(CallbackInfo tick) {
		Play.tick((Minecraft) (Object) this);
	}
}
