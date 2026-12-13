package mesh.fabric.mixin;
import mesh.fabric.Cache;

import net.minecraft.*;
import org.spongepowered.asm.mixin.*;
import org.spongepowered.asm.mixin.injection.*;
import org.spongepowered.asm.mixin.injection.callback.CallbackInfoReturnable;
import java.util.Optional;
import java.util.concurrent.CompletableFuture;

/** Only an absent Overworld record is eligible. No writes into live Anvil files. */
@Mixin(value=class_3898.class, remap=false)
abstract class CacheMixin {
    @Shadow @Final private class_3218 field_17214;

    @Inject(method="method_43383", at=@At("RETURN"), cancellable=true, remap=false)
    private void meshRead(class_1923 pos,
            CallbackInfoReturnable<CompletableFuture<Optional<class_2487>>> result) {
        if (!Cache.enabled() || field_17214.method_27983() != class_1937.field_25179) return;
        long seed = field_17214.method_8412();
        result.setReturnValue(result.getReturnValue().thenCompose(existing -> {
            if (existing.isPresent()) return CompletableFuture.completedFuture(existing);
            return Cache.lookup(pos.field_9181, pos.field_9180, seed);
        }));
    }
}
