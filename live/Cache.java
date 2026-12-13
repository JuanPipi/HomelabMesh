package mesh.fabric;

import net.minecraft.*;
import java.nio.file.*;
import java.util.Optional;
import java.util.concurrent.CompletableFuture;

/** Trusted local directory dedicated to one disposable test run. */
public final class Cache {
    private static final String ROOT = System.getenv("MESH_CACHE");
    public static boolean enabled() {
        return ROOT != null && !ROOT.isBlank() && "DISPOSABLE_WORLD".equals(System.getenv("MESH_IMPORT"));
    }

    private static Path group(int x, int z) {
        Path root = Path.of(ROOT);
        // Only consume a group published by atomic rename. Ignore loose staging files.
        for (int i=-1; i<=1; i++) {
            for (int j=-1; j<=1; j++) {
                Path folder = root.resolve("group-"+(x+i)+"-"+(z+j));
                if (Files.isRegularFile(folder.resolve("ready"))) return folder;
            }
        }
        return root;
    }

    public static CompletableFuture<Optional<class_2487>> lookup(int x, int z, long seed) {
        return CompletableFuture.supplyAsync(() -> {
            try {
                Path folder = group(x,z);
                Path file = folder.resolve(x+"."+z+".nbt.gz");
                if (!Files.isRegularFile(folder.resolve("ready")) || !Files.isRegularFile(file, LinkOption.NOFOLLOW_LINKS) ||
                    !Long.toString(seed).equals(Files.readString(folder.resolve("seed")).strip()))
                    return Optional.empty();
                var tag = class_2507.method_30613(file,class_2505.method_53899(8388608L));
                var structures = tag.method_10562("structures");
                if (tag.method_10550("xPos") != x || tag.method_10550("zPos") != z ||
                    tag.method_10550("DataVersion") != 3955 ||
                    !tag.method_10558("Status").equals("minecraft:full") ||
                    tag.method_10554("sections",10).isEmpty() ||
                    !tag.method_10554("block_entities",10).isEmpty() ||
                    !structures.method_10562("starts").method_33133() ||
                    !structures.method_10562("References").method_33133()) return Optional.empty();
                System.out.println("[Mesh] cache hit " + x + " " + z);
                return Optional.of(tag);
            } catch (Exception invalid) {
                System.err.println("[Mesh] ignored cache record " + x + " " + z);
                return Optional.empty();
            }
        });
    }
}
