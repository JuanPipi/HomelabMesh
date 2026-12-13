import java.util.*;
import java.util.function.Consumer;

/** Offline planner for a square centered on the origin. All upper bounds are exclusive. */
public final class RegionPlanner {
    record Task(int worker, int rx, int rz, int x0, int z0, int x1, int z1) {
        int chunks() { return (x1 - x0) * (z1 - z0); }
    }

    static long[] plan(int radius, int[] weights, Consumer<Task> emit) {
        if (radius < 1 || radius > 30_000_000 || weights.length == 0
                || Arrays.stream(weights).anyMatch(w -> w <= 0))
            throw new IllegalArgumentException("Expected radius 1..30000000 and positive worker weights");

        int edge = (radius + 15) / 16;
        int first = Math.floorDiv(-edge, 32);
        int last = Math.floorDiv(edge - 1, 32);
        long[] loads = new long[weights.length];
        for (int rz = first; rz <= last; rz++) {
            for (int rx = first; rx <= last; rx++) {
                // Keep a single owner per region. Prefer the least normalized load.
                int owner = 0;
                for (int i = 1; i < weights.length; i++)
                    if ((double) loads[i] / weights[i] < (double) loads[owner] / weights[owner])
                        owner = i;
                Task task = new Task(owner, rx, rz,
                    Math.max(-edge, rx * 32), Math.max(-edge, rz * 32),
                    Math.min(edge, rx * 32 + 32), Math.min(edge, rz * 32 + 32));
                emit.accept(task);
                loads[owner] += task.chunks();
            }
        }
        return loads;
    }

    public static void main(String[] args) {
        if (args.length < 2)
            throw new IllegalArgumentException("Usage: java RegionPlanner.java radiusBlocks weight1 [weight2 ...]");
        int[] weights = Arrays.stream(args).skip(1).mapToInt(Integer::parseInt).toArray();
        System.out.println("worker,regionX,regionZ,minChunkX,minChunkZ,endChunkXExclusive,endChunkZExclusive");
        long[] totals = plan(Integer.parseInt(args[0]), weights, t ->
            System.out.println((t.worker + 1) + "," + t.rx + "," + t.rz + "," + t.x0 + "," + t.z0 + "," + t.x1 + "," + t.z1));
        if (System.out.checkError()) throw new IllegalStateException("Failed to write plan");
        System.err.println("Chunks per worker " + Arrays.toString(totals));
    }
}
