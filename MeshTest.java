import java.io.*;
import java.net.*;
import java.util.*;
import java.util.concurrent.*;

public final class MeshTest {
    static final String TOKEN = UUID.randomUUID().toString();
    static void check(boolean ok) { if (!ok) throw new AssertionError(); }

    static void fault(int port, String mode) throws IOException {
        try (var s = new Socket(Mesh.HOST, port)) {
            s.setSoTimeout(5000);
            var out = new DataOutputStream(s.getOutputStream());
            var in = new DataInputStream(s.getInputStream());
            out.writeUTF(Mesh.VERSION);
            out.writeUTF(mode.equals("auth") ? "wrong" : TOKEN);
            long id = in.readLong();
            if (mode.equals("auth")) { check(id == -1); return; }
            check(id > 0);
            long result = Mesh.checksum(in.readInt(), in.readInt(), in.readInt(), in.readInt());
            if (mode.equals("disconnect")) return;
            if (!mode.equals("timeout")) {
                out.writeLong(mode.equals("stale") ? id - 1 : id);
                out.writeLong(mode.equals("corrupt") ? ~result : result);
            }
            check(in.read() == -1);
        }
    }

    public static void main(String[] args) throws Exception {
        var queue = new Mesh.Queue(10000);
        try (var pool = Executors.newVirtualThreadPerTaskExecutor(); var listener = Mesh.listen(0)) {
            int port = listener.getLocalPort();
            var server = pool.submit(() -> { Mesh.coordinate(listener, queue, TOKEN, 1500); return true; });
            for (String mode : List.of("auth", "disconnect", "stale", "corrupt", "timeout"))
                fault(port, mode);
            var clients = new ArrayList<Future<Integer>>();
            for (int i = 0; i < 3; i++) clients.add(pool.submit(() -> Mesh.worker(port, TOKEN)));
            int sum = 0;
            for (var client : clients) {
                int n = client.get(15, TimeUnit.SECONDS);
                System.out.println("worker regions=" + n);
                check(n > 0);
                sum += n;
            }
            check(server.get(5, TimeUnit.SECONDS));
            check(sum == 1600 && queue.completed == sum && queue.chunks == 1562500 && queue.retries == 4);
        }
    }
}
