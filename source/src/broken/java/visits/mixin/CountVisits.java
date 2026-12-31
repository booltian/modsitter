package visits.mixin;

import java.io.IOException;
import java.nio.file.Files;

import net.minecraft.server.MinecraftServer;
import net.minecraft.world.level.storage.LevelResource;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.injection.At;
import org.spongepowered.asm.mixin.injection.Inject;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfo;

/**
 * A tiny mod to try Modsitter with. It counts how often a world was opened, in the file visits.txt in the world's folder.
 * The mistake is in the last line: it writes "1 visits", and the next time that is not a number.
 */
@Mixin(MinecraftServer.class)
abstract class CountVisits {
	@Inject(method = "loadLevel", at = @At("TAIL"))
	private void visits$count(CallbackInfo done) throws IOException {
		var file = ((MinecraftServer) (Object) this).getWorldPath(LevelResource.ROOT).resolve("visits.txt");
		int before = Files.exists(file) ? Integer.parseInt(Files.readString(file)) : 0;
		Files.writeString(file, (before + 1) + " visits");
	}
}
