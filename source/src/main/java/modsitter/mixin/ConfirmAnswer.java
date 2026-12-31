package modsitter.mixin;

import it.unimi.dsi.fastutil.booleans.BooleanConsumer;
import net.minecraft.client.gui.screens.ConfirmScreen;
import org.spongepowered.asm.mixin.Mixin;
import org.spongepowered.asm.mixin.gen.Accessor;

/** What a yes or no does, for example to the warning about experimental worlds. */
@Mixin(ConfirmScreen.class)
public interface ConfirmAnswer {
	@Accessor("callback")
	BooleanConsumer modsitter$callback();
}
