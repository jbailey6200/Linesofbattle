"""Looks up Creator Store candidates on Roblox public web APIs (no login). Usage: python tools/intake/lookup.py out.json"""
import json, sys, urllib.request

IDS = {
    "horse": [3381058398, 101755068593529, 4924115616, 7915666367, 9846597451],
    "weapon": [4805759342, 8587336685, 8998926596, 18718683494, 9632424040, 248956191, 5016688709, 3381134223,
               14889159431, 843061969, 3161055531, 15457038560, 3160348195, 11535465072],
    "hat": [8277354730, 5050862519, 109448432383240, 8431554325, 8541201095, 110203283509069, 11164591248,
            14416887619, 15076794996],
    "coat": [10949899913],
    "map": [8982580591, 8092188374, 16528184461, 10503808796, 8891531269, 4888337594, 5601398363, 6761904326,
            4477728407, 222836185, 10703323853],
}
UA = {"User-Agent": "asset-intake-script"}


def get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


out = []
for group, ids in IDS.items():
    for i in range(0, len(ids), 10):
        chunk = ids[i:i + 10]
        try:
            data = get("https://apis.roblox.com/toolbox-service/v1/items/details?assetIds=" + ",".join(map(str, chunk)))["data"]
        except Exception as e:
            print("toolbox fail", chunk, e, file=sys.stderr)
            data = []
        found = {d["asset"]["id"]: d for d in data}
        for aid in chunk:
            d = found.get(aid)
            row = {"group": group, "id": aid}
            if d:
                a = d["asset"]; v = d.get("voting") or {}; tech = a.get("modelTechnicalDetails") or {}
                fp = d.get("fiatProduct") or {}
                row.update(name=a["name"], typeId=a["typeId"], creator=d["creator"]["name"],
                           creatorId=d["creator"]["id"], creatorType=d["creator"]["type"],
                           verified=d["creator"].get("isVerifiedCreator"),
                           updated=a.get("updatedUtc", "")[:10], created=a.get("createdUtc", "")[:10],
                           hasScripts=a.get("hasScripts"), up=v.get("upVotes"), down=v.get("downVotes"),
                           pct=v.get("upVotePercent"), free=fp.get("isFree"),
                           tris=(tech.get("objectMeshSummary") or {}).get("triangles"),
                           counts=tech.get("instanceCounts"), objectTypes=a.get("objectTypes"),
                           category=a.get("categoryPath"), desc=(a.get("description") or "")[:200])
            else:
                try:
                    e = get(f"https://economy.roblox.com/v2/assets/{aid}/details")
                    row.update(name=e.get("Name"), typeId=e.get("AssetTypeId"), creator=(e.get("Creator") or {}).get("Name"),
                               updated=(e.get("Updated") or "")[:10], free=e.get("IsPublicDomain"), note="economy only")
                except Exception as ex:
                    row["error"] = str(ex)
            out.append(row)

json.dump(out, open(sys.argv[1], "w"), indent=1)
for r in out:
    print(r["group"], r["id"], r.get("name"), "|", r.get("creator"), "|", r.get("typeId"), "| free", r.get("free"),
          "| upd", r.get("updated"), "| votes", r.get("up"), r.get("down"), r.get("pct"), "| scripts", r.get("hasScripts"),
          "| tris", r.get("tris"), "|", r.get("counts"), r.get("error", ""))
