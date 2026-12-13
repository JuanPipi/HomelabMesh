"""Read stopped probe worlds and check for duplicate or lost fixture state."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"fabric"))
from assemble import record


def state(world):
    entities = record(world,"entities",1616,1616)["Entities"]
    pigs = [e for e in entities if "meshprobe" in e.get("Tags", [])]
    if len(pigs) != 1:
        raise ValueError("Expected one tagged entity in test chunk")
    blocks = record(world,"region",1616,1616)["block_entities"]
    chest, = [b for b in blocks if (b["x"],b["y"],b["z"]) == (25862,200,25862)]
    furnace, = [b for b in blocks if (b["x"],b["y"],b["z"]) == (25860,200,25860)]
    items = {str(i["id"]):int(i["count"]) for i in furnace["Items"]}
    if len(chest["Items"]) != 1 or chest["Items"][0]["id"] != "minecraft:diamond" or chest["Items"][0]["count"] != 13:
        raise ValueError("Chest contents changed")
    if items.get("minecraft:iron_ore",0) + items.get("minecraft:iron_ingot",0) != 32:
        raise ValueError("Iron balance mismatch")
    return tuple(map(int,pigs[0]["UUID"])), int(pigs[0]["Age"]), items.get("minecraft:iron_ingot",0)


if __name__ == "__main__":
    states = [state(Path(w)) for w in sys.argv[1:]]
    if len(states)<2 or len({s[0] for s in states}) != 1:
        raise ValueError("Need at least two worlds with the same entity")
    for first,second in zip(states,states[1:]):
        if first[1] >= second[1] or first[2] > second[2]:
            raise ValueError("Unexpected age or recipe regression")
    print("Same UUID, 13 diamonds, 32 iron units. Age and ingots:",[s[1:] for s in states])
