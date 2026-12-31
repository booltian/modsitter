package modsitter.mixin;

import net.minecraft.client.gui.screens.BackupConfirmScreen;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.gen.Accessor;

/** What "I know what I'm doing" does when a world with experimental settings is opened again. */
@Mixin(BackupConfirmScreen.class)
public interface BackupAnswer {
	@Accessor("onProceed")
	BackupConfirmScreen.Listener modsitter$onProceed();
}
