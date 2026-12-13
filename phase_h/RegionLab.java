package lab;
import com.google.gson.*;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import net.fabricmc.api.DedicatedServerModInitializer;
import net.fabricmc.fabric.api.event.lifecycle.v1.ServerTickEvents;
import net.minecraft.*;
import net.minecraft.server.MinecraftServer;

/** Only active inside a disposable lab. One mailbox, processed on the server thread. */
public final class RegionLab implements DedicatedServerModInitializer {
    private final Path inbox=Path.of("request.json"), out=Path.of("response.json");
    private final Map<Integer,Integer> epochs=new HashMap<>();
    private final Set<Integer> owned=new HashSet<>();
    private int seq;
    private JsonObject stepping;
    private long until;
    public void onInitializeServer() {
        if ("PHASE_H_DISPOSABLE".equals(System.getenv("MESH_H")) && Files.exists(Path.of(".lab")))
            ServerTickEvents.END_SERVER_TICK.register(this::tick);
    }
    static void require(boolean ok,String msg) {
        if(!ok) throw new IllegalStateException(msg);
    }
    static void cmd(MinecraftServer s,String text) {
        s.method_3734().method_44252(s.method_3739().method_9217(),text);
    }
    static UUID id(int r) {return new UUID(90001L,r+20L);}
    static int x(int r) {return 64*r+24;}
    static class_2338 pos(int r,int i) {return new class_2338(x(r)+i,101,24);}
    static String loc(int r,int i) {return (x(r)+i)+" 101 24";}
    static String encode(class_2487 tag)throws IOException{
        var b=new ByteArrayOutputStream();
        class_2507.method_10634(tag,b);
        return Base64.getEncoder().encodeToString(b.toByteArray());
    }
    static class_2487 decode(String b)throws IOException{
        return class_2507.method_10629(new ByteArrayInputStream(Base64.getDecoder().decode(b)),class_2505.method_53899(1048576));
    }
    static final String[] types={"minecraft:chest","minecraft:furnace","minecraft:redstone_block","minecraft:redstone_lamp"};
    static void empty(class_3218 w,int r) {
        require(w.method_14190(id(r))==null,"duplicate UUID");
        for(int i=0;i<4;i++)
            require(class_2512.method_10686(w.method_8320(pos(r,i))).method_10558("Name").equals("minecraft:air"),"occupied block");
    }
    static class_2487 snapshot(class_3218 w,int r) {
        var e=w.method_14190(id(r));
        require(e instanceof class_1308 mob && e.method_5864()==class_1299.field_6093 && !mob.method_5987()
            && !e.method_5765() && !e.method_5782() && !e.method_31481(),"invalid pig");
        require(Math.floor(e.method_23317()/64)==r && Math.floor(e.method_23321()/64)==0,"boundary");
        var state=new class_2487();
        var tag=new class_2487();
        require(e.method_5662(tag),"cannot save pig");
        state.method_10566("pig",tag);
        state.method_10569("region",r);
        for(int i=0;i<4;i++){
            var p=pos(r,i);
            var block=class_2512.method_10686(w.method_8320(p));
            require(types[i].equals(block.method_10558("Name")),"bad block "+i);
            state.method_10566("s"+i,block);
            if(i<2)state.method_10566("b"+i,w.method_8321(p).method_38244(w.method_30349()));
        }
        return state;
    }
    void restore(class_3218 w,int r,class_2487 state) {
        empty(w,r);
        require(state.method_10550("region")==r,"wrong region");
        var pig=state.method_10562("pig");
        require(pig.method_10558("id").equals("minecraft:pig") && pig.method_25926("UUID").equals(id(r)),"identity");
        var entity=class_1299.method_5892(pig,w).orElseThrow();
        for(int i=0;i<4;i++) {
            var block=state.method_10562("s"+i);
            require(types[i].equals(block.method_10558("Name")),"schema");
            var p=pos(r,i);
            w.method_8501(p,class_2512.method_10681(class_7923.field_41175.method_46771(),block));
            if(i<2){
                var be=w.method_8321(p);
                be.method_58690(state.method_10562("b"+i),w.method_30349());
                be.method_5431();
            }
        }
        require(w.method_8649(entity),"spawn refused");
    }
    void init(MinecraftServer s,int r) {
        int a=x(r);
        cmd(s,"forceload add "+a+" 24");
        cmd(s,"fill "+(a-5)+" 100 19 "+(a+5)+" 103 29 glass hollow");
    }
    void seed(MinecraftServer s,int r) {
        var u=id(r);
        cmd(s,"summon pig "+(x(r)-2)+".5 101 24.5 {UUID:[I;0,90001,0,"+u.getLeastSignificantBits()+"],Age:-16000,PersistenceRequired:1b}");
        cmd(s,"setblock "+loc(r,0)+" chest{Items:[{Slot:0b,id:\"minecraft:diamond\",count:"+(13+r)+"}]}");
        cmd(s,"setblock "+loc(r,1)+" furnace{CookTimeTotal:200s,Items:[{Slot:0b,id:\"minecraft:iron_ore\",count:8},{Slot:1b,id:\"minecraft:coal\",count:2}]}");
        cmd(s,"setblock "+loc(r,3)+" redstone_lamp");
        cmd(s,"setblock "+loc(r,2)+" redstone_block");
    }
    // A single controlled eastbound crossing between cells 0 and 1.
    private boolean crossed;
    JsonObject walker(MinecraftServer s,String op,int r,JsonObject q)throws Exception{
        var w=s.method_30002();
        var pig=w.method_14190(id(5));
        var reply=new JsonObject();
        if(op.equals("walk-empty")){
            require(pig==null,"walker remains");
            return reply;
        }
        require((r==0 || r==1) && owned.contains(r) && epochs.get(r)==q.get("epoch").getAsInt(),"walker authority");
        if(op.equals("walk-start")){
            require(r==0 && !crossed && pig==null,"already started");
            cmd(s,"summon pig 63.75 106 24.5 {UUID:[I;0,90001,0,25],Age:-4000,Motion:[0.8d,0.0d,0.0d],NoGravity:1b,PersistenceRequired:1b}");
            pig=w.method_14190(id(5));
            crossed=true;
        }else if(op.equals("walk-accept")){
            require(r==1 && !crossed && pig==null,"duplicate walker");
            var tag=decode(q.get("state").getAsString());
            require(tag.method_10558("id").equals("minecraft:pig") && id(5).equals(tag.method_25926("UUID")),"wrong walker");
            pig=class_1299.method_5892(tag,w).orElseThrow();
            require(Math.floor(pig.method_23317()/64)==1 && Math.floor(pig.method_23321()/64)==0,"wrong destination");
            require(w.method_8649(pig),"spawn failed");
            crossed=true;
        }
        require(pig instanceof class_1308 mob && !mob.method_5987() && !pig.method_5765() && !pig.method_5782(),"walker unavailable");
        var data=new class_2487();
        require(pig.method_5662(data),"walker save");
        reply.addProperty("x",pig.method_23317());
        reply.addProperty("z",pig.method_23321());
        reply.addProperty("state",encode(data));
        reply.addProperty("age",data.method_10550("Age"));
        reply.addProperty("uuid",pig.method_5845());
        reply.addProperty("motion",data.method_10580("Motion").toString());
        if(op.equals("walk-release")){
            require(r==0 && pig.method_23317()>=64 && data.equals(decode(q.get("state").getAsString())),"walker changed");
            pig.method_31472();
        }
        return reply;
    }
    JsonObject execute(MinecraftServer s,JsonObject q)throws Exception {
        var w=s.method_30002();
        var m=s.method_54833();
        var op=q.get("op").getAsString();
        var result=new JsonObject();
        require(s.method_3760().method_14574()==0,"no players allowed");
        if(op.equals("init")){
            require(seq==1,"already initialized");
            m.method_54675(true);
            cmd(s,"forceload add 63 24 64 24");
            for(String rule:List.of("doMobSpawning","doTileDrops","doMobLoot","doDaylightCycle"))
                cmd(s,"gamerule "+rule+" false");
            for(int j=-1;j<=1;j++)cmd(s,"forceload add "+x(j)+" 24");
            return result;
        }
        require(m.method_54754() && !m.method_54752(),"not frozen");
        if(op.equals("step")){
            int ticks=q.get("ticks").getAsInt();
            require(ticks>0 && ticks<=400,"ticks");
            until=w.method_8510()+ticks;
            require(m.method_54672(ticks),"step refused");
            stepping=result;
            return null;
        }
        int r=q.get("region").getAsInt(), epoch=q.get("epoch").getAsInt();
        require(r>=-1 && r<=1,"region");
        if(op.startsWith("walk-"))return walker(s,op,r,q);
        int prev=epochs.getOrDefault(r,0);
        if(op.equals("build")){require(prev==0 && !owned.contains(r),"already used");init(s,r);return result;}
        if(op.equals("absent")){empty(w,r);require(!owned.contains(r),"owned");return result;}
        if(op.equals("seed") || op.equals("install")){
            require(!owned.contains(r) && epoch>prev,"stale grant");
            empty(w,r);
            if(op.equals("seed")){require(epoch==1,"seed epoch");seed(s,r);}
            else restore(w,r,decode(q.get("state").getAsString()));
            epochs.put(r,epoch);
            owned.add(r);
        }
        require(owned.contains(r) && epoch==epochs.get(r),"not owner");
        if(op.equals("release")){
            require(snapshot(w,r).equals(decode(q.get("state").getAsString())),"state changed");
            w.method_14190(id(r)).method_31472();
            for(int i=3;i>=0;i--){
                if(i<2)cmd(s,"data remove block "+loc(r,i)+" Items");
                w.method_8501(pos(r,i),class_2246.field_10124.method_9564());
            }
            owned.remove(r);
            return result;
        }
        if(op.equals("on")){cmd(s,"setblock "+loc(r,2)+" redstone_block");return result;}
        if(op.equals("off")){cmd(s,"setblock "+loc(r,2)+" air");return result;}
        if(op.equals("lamp")){
            result.addProperty("lit",class_2512.method_10686(w.method_8320(pos(r,3))).method_10562("Properties").method_10558("lit"));
            return result;
        }
        require(Set.of("seed","install","read").contains(op),"unknown operation");
        var state=snapshot(w,r);
        result.addProperty("state",encode(state));
        result.addProperty("blocks",java.util.stream.IntStream.range(0,4).mapToObj(i->state.method_10562("s"+i).toString()).toList().toString());
        result.addProperty("age",state.method_10562("pig").method_10550("Age"));
        result.addProperty("uuid",state.method_10562("pig").method_25926("UUID").toString());
        result.addProperty("chest",state.method_10562("b0").toString());
        result.addProperty("furnace",state.method_10562("b1").toString());
        result.addProperty("pos",state.method_10562("pig").method_10580("Pos").toString());
        result.addProperty("mspt",s.method_54832());
        return result;
    }
    void tick(MinecraftServer s) {
        if(stepping==null && !Files.exists(inbox))return;
        JsonObject response;
        try{
            if(stepping!=null){
                if(s.method_54833().method_54752())return;
                response=stepping; stepping=null;
                require(s.method_30002().method_8510()==until,"tick drift");
            }else{
                var q=JsonParser.parseString(Files.readString(inbox)).getAsJsonObject();
                Files.delete(inbox);
                require(q.get("seq").getAsInt()==seq+1,"out of order");
                seq++;
                response=execute(s,q);
                if(response==null)return;
            }
        }catch(Exception ex){response=new JsonObject();response.addProperty("error",ex.toString());}
        try{
            response.addProperty("seq",seq);
            response.addProperty("time",s.method_30002().method_8510());
            var tmp=Path.of("out.tmp");
            Files.writeString(tmp,response.toString());
            Files.move(tmp,out,StandardCopyOption.ATOMIC_MOVE);
        }catch(IOException ex){throw new UncheckedIOException(ex);}
    }
}
