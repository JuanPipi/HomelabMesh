import unittest
import io
from pathlib import Path
from tempfile import TemporaryDirectory
from contextlib import redirect_stdout
from hub import Hub


class TestScheduling(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.h = Hub(Path(folder.name),42,64,True)
        self.report("a")
        self.report("b",ms=30)

    def report(self, name, ms=10, t=0, players=(), tps=20, heap=.5,seed="42"):
        self.h.report(name,dict(seed=seed,tps=tps,mspt=ms,heap=heap,players=players),t)

    def test_balancing(self):
        self.h.add((32,0))
        self.h.add((33,0))
        self.h.add((65,0))
        self.assertEqual(self.h.assign("b",0),{})
        first = self.h.assign("a",0)
        self.assertEqual(self.h.assign("b",0)["x"],65)
        self.h.cancel("a")
        self.report("c")
        self.assertEqual(self.h.assign("c",0)["x"],first["x"])
        self.assertEqual(self.h.assign("c",0),{})
        with self.assertRaises(ValueError):
            self.h.accept("a",first["id"],"",0)

    def test_pressure(self):
        for opts in ({"ms":50},{"tps":5},{"heap":.92}):
            self.report("a",**opts)
            self.h.add((-1,0))
            self.assertEqual(self.h.assign("a",0),{})
        self.assertEqual(self.h.assign("b",0)["x"],-1)

    def test_expiry(self):
        self.h.add((2,3))
        first = self.h.assign("a",0)
        self.report("b",t=56)
        second = self.h.assign("b",56)
        self.assertNotEqual(first["id"],second["id"])
        with self.assertRaises(ValueError):
            self.h.accept("b",first["id"],"",57)

    def test_movement(self):
        self.report("a",players=[[1,1]])
        self.report("a",players=[[2,1]])
        self.assertEqual(len(self.h.queue),25)
        self.assertIn((14,1),self.h.groups)
        self.report("a",players=[[2,1]])
        self.assertEqual(len(self.h.queue),25)
        with self.assertRaises(ValueError):
            self.report("b",seed="41")

    def test_dedup(self):
        self.h.group((1,1))
        self.h.group((2,1))
        self.assertEqual(len(self.h.queue),30)
        for i in range(100):
            self.h.add((i,20))
        self.assertEqual(len(self.h.queue),64)


if __name__ == "__main__":
    with redirect_stdout(io.StringIO()):
        unittest.main()
