package mesh.fabric;

import com.google.gson.*;
import net.fabricmc.api.DedicatedServerModInitializer;
import net.fabricmc.fabric.api.event.lifecycle.v1.ServerLifecycleEvents;
import net.fabricmc.fabric.api.event.lifecycle.v1.ServerTickEvents;
import net.minecraft.*;
import net.minecraft.server.MinecraftServer;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicReference;

/** Experimental worker. Only the tick callback reads live game objects. */
public final class Live implements DedicatedServerModInitializer {
    record Work(long id, int x, int z, CompletableFuture<class_2487> result) {}
    private final AtomicReference<Work> pending = new AtomicReference<>();
    private volatile JsonObject metrics;
    private volatile Thread network;
    private long start = System.nanoTime();
    private int ticks;
    private final com.sun.management.OperatingSystemMXBean os = (com.sun.management.OperatingSystemMXBean) java.lang.management.ManagementFactory.getOperatingSystemMXBean();
    private long lastCpu = os.getProcessCpuTime();
    private long lastSample = System.nanoTime();

    @Override public void onInitializeServer() {
        if (!"DISPOSABLE_WORLD".equals(System.getenv("MESH_LIVE"))) return;
        if ("DISPOSABLE_WORLD".equals(System.getenv("MESH_PILOT")))
            throw new IllegalArgumentException("Select a single mesh mode");
        String token = System.getenv("MESH_TOKEN");
        String name = System.getenv("MESH_NODE");
        if (name == null || !name.matches("[a-zA-Z0-9_-]{1,32}") || token == null || !token.matches("[a-f0-9]{64}"))
            throw new IllegalArgumentException("Set MESH_NODE and a 32-byte lowercase hex MESH_TOKEN");
        int port = Integer.parseInt(System.getenv().getOrDefault("MESH_PORT", "29555"));
        ServerTickEvents.END_SERVER_TICK.register(this::tick);
        ServerLifecycleEvents.SERVER_STARTED.register(server -> {
            start = System.nanoTime();
            network = Thread.startVirtualThread(() -> run(name, token, port));
        });
        ServerLifecycleEvents.SERVER_STOPPING.register(server -> {
            if (network != null) network.interrupt();
        });
    }

    private void tick(MinecraftServer server) {
        var world = server.method_30002();
        if (++ticks == 20) {
            long now = System.nanoTime();
            var m = new JsonObject();
            m.addProperty("tps", Math.min(20, 20e9 / (now - start)));
            m.addProperty("mspt", server.method_54832());
            long cpu = os.getProcessCpuTime();
            if (cpu >= lastCpu && lastCpu >= 0 && now > lastSample)
                m.addProperty("cores", (double)(cpu-lastCpu)/(now-lastSample));
            lastCpu = cpu;
            lastSample = now;
            m.addProperty("seed", Long.toString(world.method_8412()));
            var rt = Runtime.getRuntime();
            m.addProperty("heap", (double)(rt.totalMemory() - rt.freeMemory()) / rt.maxMemory());
            var positions = new JsonArray();
            for (var player : world.method_18456()) {
                var pos = player.method_31476();
                var point = new JsonArray();
                point.add(pos.field_9181);
                point.add(pos.field_9180);
                positions.add(point);
                if (positions.size() >= 10) break;
            }
            m.add("players", positions);
            metrics = m;
            start = now;
            ticks = 0;
        }
        Work w = pending.getAndSet(null);
        if (w == null || w.result.isDone()) return;
        try {
            // Ask for FULL asynchronously, then snapshot only on the game thread.
            world.method_14178().method_17299(w.x, w.z, class_2806.field_12803, true)
                .whenCompleteAsync((optional, error) -> {
                    if (w.result.isDone()) return;
                    if (error != null) { w.result.completeExceptionally(error); return; }
                    try {
                        var chunk = optional.method_57130(null);
                        if (chunk == null) throw new IOException("Chunk unavailable");
                        w.result.complete(class_2852.method_12410(world, chunk).method_10553());
                    } catch (Exception e) { w.result.completeExceptionally(e); }
                }, server);
        } catch (RuntimeException e) { w.result.completeExceptionally(e); }
    }

    private JsonObject request(JsonObject reply) throws Exception {
        long id = reply.get("id").getAsLong();
        int x = reply.get("x").getAsInt(), z = reply.get("z").getAsInt();
        if (Math.abs((long)x)>1874999 || Math.abs((long)z)>1874999) throw new IOException("Bounds");
        var result = new CompletableFuture<class_2487>();
        var work = new Work(id,x,z,result);
        if (!pending.compareAndSet(null, work)) throw new IOException("Busy");
        try {
            var tag = result.get(45, TimeUnit.SECONDS);
            var bytes = new ByteArrayOutputStream();
            class_2507.method_10634(tag, bytes);
            var data = new JsonObject();
            data.addProperty("id", id);
            data.addProperty("nbt", Base64.getEncoder().encodeToString(bytes.toByteArray()));
            return data;
        } finally {
            result.cancel(false);
            pending.compareAndSet(work,null);
        }
    }

    private void run(String node, String token, int port) {
        try {
            while (metrics == null) Thread.sleep(100);
            while (!Thread.currentThread().isInterrupted()) {
                try (Socket socket = new Socket("127.0.0.1",port)) {
                    socket.setSoTimeout(15000);
                    var in = new BufferedReader(new InputStreamReader(socket.getInputStream(), StandardCharsets.UTF_8));
                    var out = new BufferedWriter(new OutputStreamWriter(socket.getOutputStream(), StandardCharsets.UTF_8));
                    JsonObject data = new JsonObject();
                    while (!Thread.currentThread().isInterrupted()) {
                        data.addProperty("node",node);
                        data.addProperty("token",token);
                        data.add("metrics", metrics);
                        data.addProperty("cpuNs",os.getProcessCpuTime());
                        out.write(data.toString());
                        out.newLine();
                        out.flush();
                        String line = in.readLine();
                        if (line == null) throw new EOFException();
                        var reply = JsonParser.parseString(line).getAsJsonObject();
                        if (reply.has("id")) data = request(reply);
                        else { data = new JsonObject(); Thread.sleep(150); }
                    }
                } catch (InterruptedException e) { throw e; }
                catch (Exception e) {
                    System.err.println("[Mesh] retry: " + e.getClass().getSimpleName());
                    Thread.sleep(3000);
                }
            }
        } catch (InterruptedException e) { Thread.currentThread().interrupt(); }
    }
}
