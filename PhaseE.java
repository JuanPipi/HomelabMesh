import java.net.ServerSocket;
import java.util.ArrayList;
import java.util.concurrent.*;

/** Four regions, three fixed owners. The port identifies the worker slot. */
public final class PhaseE {
    static Mesh.Queue slot(int index) {
        if (index < 0 || index > 2) throw new IllegalArgumentException("Invalid slot");
        var q = new Mesh.Queue(32, 32);
        q.pending.removeIf(t -> ((t.rz() - 31) * 2 + t.rx() - 31) % 3 != index);
        return q;
    }

    public static void main(String[] args) throws Exception {
        String token = System.getenv("MESH_TOKEN");
        if (token == null || token.isBlank() || token.length() < 32 || token.length() > 256)
            throw new IllegalArgumentException("Invalid MESH_TOKEN");
        int port = Integer.parseInt(args[0]);
        if (port < 1024 || port > 65533) throw new IllegalArgumentException("Invalid base port");
        try (var pool = Executors.newVirtualThreadPerTaskExecutor();
             ServerSocket a = Mesh.listen(port); ServerSocket b = Mesh.listen(port+1);
             ServerSocket c = Mesh.listen(port+2)) {
            var sockets = new ServerSocket[]{a,b,c};
            var jobs = new ArrayList<Future<Long>>();
            for (int i=0; i<3; i++) {
                int index = i;
                jobs.add(pool.submit(() -> {
                    var q = slot(index);
                    Mesh.coordinate(sockets[index], q, token, 180000, "HomelabMesh/fabric-d-1");
                    return q.chunks;
                }));
            }
            System.out.println("Listening on loopback ports " + port + ".." + (port+2));
            long total = 0;
            for (var job : jobs) total += job.get(10, TimeUnit.MINUTES);
            if (total != 16) throw new IllegalStateException("Incomplete pilot");
            System.out.println("All 16 loads acknowledged. Save and stop workers before export.");
        }
    }
}
