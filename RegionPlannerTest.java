import java.util.*;

public final class RegionPlannerTest {
    static void check(boolean ok) {
        if (!ok) throw new AssertionError();
    }

    static void verify(int radius, int... weights) {
        int edge = (radius - 1) / 16 + 1;
        int side = 2 * edge;
        BitSet seen = new BitSet(side * side);
        Set<String> regions = new HashSet<>();
        long[] totals = RegionPlanner.plan(radius, weights, t -> {
            check(regions.add(t.rx() + "," + t.rz()));
            check(t.chunks() > 0);
            for (int z = t.z0(); z < t.z1(); z++)
                for (int x = t.x0(); x < t.x1(); x++) {
                    check(x >= -edge && x < edge && z >= -edge && z < edge);
                    check(Math.floorDiv(x, 32) == t.rx() && Math.floorDiv(z, 32) == t.rz());
                    int key = (z + edge) * side + x + edge;
                    check(!seen.get(key));
                    seen.set(key);
                }
        });
        check(seen.cardinality() == side * side && Arrays.stream(totals).sum() == side * side);
        if (radius == 10000) check(regions.size() == 1600 && seen.cardinality() == 1562500);
    }

    public static void main(String[] args) {
        for (int radius : new int[]{1, 15, 16, 17, 511, 512, 513, 10000})
            for (int[] weights : new int[][]{{1}, {1, 1}, {3, 2, 1}})
                verify(radius, weights);
        check(Arrays.equals(RegionPlanner.plan(1536, new int[]{2, 1}, t -> {}),
            new long[]{24 * 1024, 12 * 1024}));
        try {
            RegionPlanner.plan(512, new int[]{1, 0}, t -> {});
            throw new AssertionError();
        } catch (IllegalArgumentException expected) { }
        System.out.println("All planner checks passed");
    }
}
