import unittest
from tempfile import TemporaryDirectory
from authority import Authority,region,choose

class Fake:
    def __init__(self,owner):
        self.present=owner
        self.installs=0
    def call(self,op,*args,**kw):
        if op=='absent':
            if self.present:raise RuntimeError('occupied')
        elif op=='release':self.present=False
        elif op=='install':
            if self.present:raise RuntimeError('duplicate')
            self.present=True
            self.installs+=1
        elif op=='read':
            if not self.present:raise RuntimeError('missing')
            return dict(uuid='one',age=12,chest=13,furnace=60,pos='A',blocks='B',state='C')
        else:raise AssertionError(op)

class Tests(unittest.TestCase):
    def setUp(self):
        self.t=TemporaryDirectory()
        self.addCleanup(self.t.cleanup)
        self.nodes=[Fake(True),Fake(False),Fake(False)]
        self.a=Authority(self.t.name,self.nodes)
        self.addCleanup(lambda:self.a.close())
        self.a.register(0,0)
    def test_lock(self):
        with self.assertRaises(BlockingIOError):Authority(self.t.name,self.nodes)
    def test_coords(self):
        self.assertEqual(region(-.1,-64.1),(-1,-2))
        self.assertEqual(region(64,63.99),(1,0))
    def test_plan(self):
        load={0:48,1:20,2:44}
        self.assertEqual(self.a.rebalance(load),(0,1))
        self.assertIsNone(self.a.rebalance(load,[(65,4)]))
        self.assertIsNone(self.a.rebalance({0:48,1:41,2:44}))
        self.assertIsNone(self.a.rebalance({0:18,1:15,2:16}))
        with self.assertRaises(ValueError):choose(0,{0:42,1:float('nan')})
    def test_corrupt(self):
        self.a.move(0,1,'detached')
        with self.a.db:self.a.db.execute("UPDATE regions SET payload='bad'")
        with self.assertRaisesRegex(RuntimeError,'bad checkpoint'):self.a.resume(0)
        self.assertFalse(any(n.present for n in self.nodes))
    def test_restart(self):
        self.a.move(0,2,'installed')
        self.a.close()
        self.a=Authority(self.t.name,self.nodes)
        with self.assertRaises(RuntimeError):self.a.advance(1)
        self.a.resume(0)
        self.assertEqual(self.nodes[2].installs,1)
        self.assertEqual(self.a.row(0)[:3],(2,2,'active'))
    def test_ambiguous(self):
        self.a.move(0,1,'installed')
        self.nodes[1].present=False
        with self.assertRaises(RuntimeError):self.a.resume(0)
        self.assertEqual(self.nodes[1].installs,1)
    def test_destination(self):
        self.nodes[1].present=True
        with self.assertRaises(RuntimeError):self.a.move(0,1)
        self.assertTrue(self.nodes[0].present)
if __name__=='__main__':unittest.main()
