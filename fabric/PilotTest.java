package mesh.fabric;

import java.util.HashSet;
import java.util.concurrent.*;

public class PilotTest {
    public static void main(String[] args) throws Exception {
        Pilot pilot = new Pilot();
        var seen = new HashSet<String>();
        var result = new FutureTask<>(() -> pilot.run(Integer.parseInt(args[0]), System.getenv("MESH_TOKEN")));
        Thread.startVirtualThread(result);
        for (int i = 0; i < 16; i++) {
            var request = pilot.next(5);
            if (request == null || !seen.add(request.x() + "," + request.z()))
                throw new AssertionError("Missing or duplicate request");
            request.done().complete(null);
        }
        if (result.get(5, TimeUnit.SECONDS) != 16) throw new AssertionError();
        System.out.println("Pilot protocol OK: 16 unique simulated loads");
    }
}
