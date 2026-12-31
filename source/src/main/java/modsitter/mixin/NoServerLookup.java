package modsitter.mixin;

import java.util.Optional;

import net.minecraft.client.multiplayer.resolver.ResolvedServerAddress;
import net.minecraft.client.multiplayer.resolver.ServerAddress;
import net.minecraft.client.multiplayer.resolver.ServerNameResolver;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;

/** Looking for a server goes past the settings in modsitter.ps1 that keep the game off the internet, so no server is ever found. */
@Mixin(ServerNameResolver.class)
abstract class NoServerLookup {
	@Inject(method = "resolveAddress", at = @At("HEAD"), cancellable = true)
	private void modsitter$nobodyThere(ServerAddress server, CallbackInfoReturnable<Optional<ResolvedServerAddress>> found) {
		found.setReturnValue(Optional.empty());
	}
}
