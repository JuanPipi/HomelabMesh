package mesh.fabric;

import net.fabricmc.api.DedicatedServerModInitializer;
import net.fabricmc.fabric.api.event.lifecycle.v1.ServerLifecycleEvents;
import net.fabricmc.fabric.api.event.lifecycle.v1.ServerTickEvents;
import java.io.*;
import java.net.*;
import java.util.concurrent.*;

public final class Pilot implements DedicatedServerModInitializer {
    record Request(int x, int z, CompletableFuture<Void> done) {}
    private final BlockingQueue<Request> requests = new ArrayBlockingQueue<>(1);
    private volatile Thread worker;

    @Override public void onInitializeServer() {
        if (!"DISPOSABLE_WORLD".equals(System.getenv("MESH_PILOT"))) return;
        String token = System.getenv("MESH_TOKEN");
        if (token == null || token.isBlank() || token.length() < 32 || token.length() > 256)
            throw new IllegalArgumentException("Missing or invalid MESH_TOKEN");
        int port = Integer.parseInt(System.getenv().getOrDefault("MESH_PORT", "29489"));
        ServerTickEvents.END_SERVER_TICK.register(server -> {
            Request r = requests.poll();
            if (r == null || r.done.isDone()) return;
            try {
                // Intermediary 1.21.1: MinecraftServer.getOverworld().getChunk(x,z)
                var chunk = server.method_30002().method_8497(r.x, r.z);
                if (chunk == null) throw new IllegalStateException("Missing chunk");
                r.done.complete(null);
            } catch (RuntimeException e) {
                r.done.completeExceptionally(e);
            }
        });
        ServerLifecycleEvents.SERVER_STARTED.register(server -> {
            worker = Thread.startVirtualThread(() -> {
                try {
                    int count = run(port, token);
                    System.out.println("[HomelabMesh] loaded chunks=" + count);
                } catch (Exception e) {
                    System.err.println("[HomelabMesh] pilot stopped: " + e);
                }
            });
        });
        ServerLifecycleEvents.SERVER_STOPPING.register(server -> {
            if (worker != null) worker.interrupt();
            requests.clear();
        });
    }

    Request next(long seconds) throws InterruptedException {
        return requests.poll(seconds, TimeUnit.SECONDS);
    }

    int run(int port, String token) throws Exception {
        int count = 0;
        try (Socket socket = new Socket("127.0.0.1", port)) {
            socket.setSoTimeout(200000);
            socket.setTcpNoDelay(true);
            var in = new DataInputStream(socket.getInputStream());
            var out = new DataOutputStream(new BufferedOutputStream(socket.getOutputStream()));
            out.writeUTF("HomelabMesh/fabric-d-1");
            out.writeUTF(token);
            out.flush();
            while (true) {
                long id = in.readLong();
                if (id == 0) return count;
                if (id < 0) throw new IOException("Rejected by coordinator");
                int x0 = in.readInt(), z0 = in.readInt(), x1 = in.readInt(), z1 = in.readInt();
                if (x0 < 1022 || z0 < 1022 || x1 > 1026 || z1 > 1026 || x0 >= x1 || z0 >= z1)
                    throw new IOException("Outside pilot bounds");
                long hash = 1;
                for (int z = z0; z < z1; z++) {
                    for (int x = x0; x < x1; x++) {
                        if (count >= 16) throw new IOException("Pilot budget exhausted");
                        var done = new CompletableFuture<Void>();
                        requests.put(new Request(x, z, done));
                        try { done.get(40, TimeUnit.SECONDS); }
                        finally { done.cancel(false); }
                        hash = 31 * hash + (((long)x << 32) ^ Integer.toUnsignedLong(z));
                        count++;
                    }
                }
                out.writeLong(id);
                out.writeLong(hash);
                out.flush();
            }
        }
    }
}
