import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.*;

/** Loopback transport. Use SSH forwarding between machines. */
public final class Mesh {
    static final String VERSION = "HomelabMesh/1";
    static final String HOST = "127.0.0.1";

    static final class Queue {
        private final Deque<RegionPlanner.Task> pending = new ArrayDeque<>();
        private final Map<Long, RegionPlanner.Task> active = new HashMap<>();
        private long sequence;
        int completed;
        long chunks;
        int retries;

        Queue(int radius) { this(radius, 0); }

        Queue(int radius, int offsetRegions) {
            if (radius > 65536) throw new IllegalArgumentException("Pilot radius limit is 65536");
            int delta = offsetRegions * 32;
            RegionPlanner.plan(radius, new int[]{1}, t -> pending.add(new RegionPlanner.Task(
                t.worker(), t.rx() + offsetRegions, t.rz() + offsetRegions,
                t.x0() + delta, t.z0() + delta, t.x1() + delta, t.z1() + delta)));
        }

        synchronized long take() throws InterruptedException {
            while (pending.isEmpty() && !active.isEmpty()) wait();
            if (pending.isEmpty()) return 0;
            active.put(++sequence, pending.remove());
            return sequence;
        }

        synchronized RegionPlanner.Task task(long id) { return active.get(id); }

        synchronized void finish(long id, boolean accepted) {
            RegionPlanner.Task task = active.remove(id);
            if (task == null) throw new IllegalStateException("Unknown attempt");
            if (accepted) {
                completed++;
                chunks += task.chunks();
            } else {
                retries++;
                pending.addFirst(task);
            }
            notifyAll();
        }

        synchronized boolean done() { return pending.isEmpty() && active.isEmpty(); }
    }

    // Exercise the exact chunk coordinates without loading any Minecraft classes.
    static long checksum(int x0, int z0, int x1, int z1) throws IOException {
        if (x1 <= x0 || z1 <= z0 || (long)x1 - x0 > 32 || (long)z1 - z0 > 32)
            throw new IOException("Invalid bounds");
        long hash = 1;
        for (int z = z0; z < z1; z++)
            for (int x = x0; x < x1; x++)
                hash = 31 * hash + (((long)x << 32) ^ Integer.toUnsignedLong(z));
        return hash;
    }

    static void serve(Socket socket, Queue queue, String token, int timeout, String protocol) {
        try (socket) {
            socket.setSoTimeout(timeout);
            socket.setTcpNoDelay(true);
            var in = new DataInputStream(socket.getInputStream());
            var out = new DataOutputStream(new BufferedOutputStream(socket.getOutputStream()));
            if (!protocol.equals(in.readUTF()) || !MessageDigest.isEqual(
                    token.getBytes(StandardCharsets.UTF_8), in.readUTF().getBytes(StandardCharsets.UTF_8))) {
                out.writeLong(-1);
                out.flush();
                return;
            }
            while (true) {
                long id = queue.take();
                if (id == 0) {
                    out.writeLong(0);
                    out.flush();
                    return;
                }
                boolean accepted = false;
                try {
                    var t = queue.task(id);
                    out.writeLong(id);
                    out.writeInt(t.x0());
                    out.writeInt(t.z0());
                    out.writeInt(t.x1());
                    out.writeInt(t.z1());
                    out.flush();
                    if (in.readLong() != id ||
                        in.readLong() != checksum(t.x0(), t.z0(), t.x1(), t.z1()))
                        throw new IOException("Bad result");
                    accepted = true;
                } finally {
                    queue.finish(id, accepted);
                }
            }
        } catch (IOException e) {
            System.err.println("Session closed: " + e.getClass().getSimpleName());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    static ServerSocket listen(int port) throws IOException {
        return new ServerSocket(port, 32, InetAddress.getByName(HOST));
    }

    static void coordinate(ServerSocket listener, Queue queue, String token, int timeout) throws IOException {
        coordinate(listener, queue, token, timeout, VERSION);
    }

    static void coordinate(ServerSocket listener, Queue queue, String token, int timeout, String protocol) throws IOException {
        listener.setSoTimeout(200);
        var slots = new Semaphore(32);
        try (listener; var pool = Executors.newVirtualThreadPerTaskExecutor()) {
            while (!queue.done()) {
                try {
                    Socket s = listener.accept();
                    if (!slots.tryAcquire()) { s.close(); continue; }
                    pool.submit(() -> {
                        try { serve(s, queue, token, timeout, protocol); }
                        finally { slots.release(); }
                    });
                } catch (SocketTimeoutException ignored) { /* poll completion */ }
            }
        }
        System.out.printf("regions=%d chunks=%d retries=%d%n", queue.completed, queue.chunks, queue.retries);
    }

    static int worker(int port, String token) throws IOException {
        try (var socket = new Socket(HOST, port)) {
            socket.setTcpNoDelay(true);
            socket.setSoTimeout(60000);
            var in = new DataInputStream(socket.getInputStream());
            var out = new DataOutputStream(new BufferedOutputStream(socket.getOutputStream()));
            out.writeUTF(VERSION);
            out.writeUTF(token);
            out.flush();
            int count = 0;
            while (true) {
                long id = in.readLong();
                if (id < 0) throw new IOException("Authorization rejected");
                if (id == 0) return count;
                long result = checksum(in.readInt(), in.readInt(), in.readInt(), in.readInt());
                out.writeLong(id);
                out.writeLong(result);
                out.flush();
                count++;
            }
        }
    }

    public static void main(String[] args) throws IOException {
        String token = System.getenv("MESH_TOKEN");
        if (token == null || token.isBlank() || token.length() < 32 || token.length() > 256)
            throw new IllegalArgumentException("Set MESH_TOKEN (32-256 characters)");
        boolean remoteArea = args.length == 3 && args[0].equals("fabric-d");
        boolean fabric = remoteArea || (args.length == 3 && args[0].equals("fabric-pilot"));
        if (args.length == 3 && (fabric || args[0].equals("coordinator"))) {
            if (fabric && Integer.parseInt(args[2]) > 32) throw new IllegalArgumentException("Pilot limited to 32 blocks");
            Queue queue = new Queue(Integer.parseInt(args[2]), remoteArea ? 32 : 0);
            var listener = listen(Integer.parseInt(args[1]));
            System.out.println("Listening on " + listener.getLocalSocketAddress());
            coordinate(listener, queue, token, fabric ? 180000 : 15000, remoteArea ? "HomelabMesh/fabric-d-1" : fabric ? "HomelabMesh/fabric-pilot-1" : VERSION);
        } else if (args.length == 2 && args[0].equals("worker")) {
            System.out.println("regions=" + worker(Integer.parseInt(args[1]), token));
        } else throw new IllegalArgumentException("Expected coordinator|fabric-pilot|fabric-d PORT RADIUS or worker PORT");
    }
}
