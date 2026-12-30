"""Build the two exposed risers of the existing radius-one hex kit.

Run with python3 -B tools/art/build_platform_edges.py.  The surface at Y=0 is
the upper landing. Only the two riser files and their manifest entries change.
"""

import json
from build_hex_terrain_kit import APOTHEM as X, Mesh, OUT, tint

HEIGHT = 0.52
OUTWARD = (1, 0, 0)


def course(mesh, lower, upper, color, cuts, tones):
    """Lower/upper give (depth relative to hex edge, y) along a ledge profile."""
    d0, y0 = lower
    d1, y1 = upper
    normal = (y1 - y0, d0 - d1, 0)
    for a, b, tone in zip(cuts, cuts[1:], tones):
        mesh.face([(X + d0, y0, a), (X + d0, y0, b),
                   (X + d1, y1, b), (X + d1, y1, a)], tint(color, tone), normal)


def cornice(mesh, color, joints):
    # Mitered coping stones fit the 60-degree turns, even on a lone hex.
    # A narrow, sloping outer lip catches sunlight above the dark reveal.
    profile = [(-.15, .002), (-.12, .047), (-.027, .047),
               (.004, .008), (.004, -.075), (-.027, -.108)]
    tones = (.89, 1.0, 1.17, .85, .56)
    for i, (a, b) in enumerate(zip(joints, joints[1:])):
        block = tint(color, (1., .86, .97, .92)[i])
        for (d0, y0), (d1, y1), v in zip(profile, profile[1:], tones):
            def p(d, y, z):
                return (X+d, y, z * (X+d)/X)

            mesh.face([p(d0, y0, a), p(d0, y0, b), p(d1, y1, b), p(d1, y1, a)],
                      tint(block, v), (y0-y1, d1-d0, 0))
    for z in joints[1:-1]:
        mesh.line((X-.12, .049, z*.86), (X-.025, .049, z*.971), .018, tint(color, .5))


def keep():
    mesh = Mesh("keep_platform")
    ash = (.50, .465, .405)
    # Solid backing, recessed mortar, staggered ashlar, worn brass cramps.
    course(mesh, (0, -HEIGHT-.03), (0, 0), (.205, .195, .185), (-.5,.5), (1.,))
    for y, h, joints in [(-.424, .185, (-.5, -.19, .245, .5)),
                         (-.218, .196, (-.5, .063, .5))]:
        for i, (a,b) in enumerate(zip(joints, joints[1:])):
            value = (1.06,.91,.98)[i] * (1 if y > -.3 else .78)
            mesh.block((X-.019,y,(a+b)*.5), (.111,h,b-a-.012), tint(ash, value), .026)
    cornice(mesh, (.72,.655,.51), (-.5, -.24, .22, .5))
    # A wide central dovetail, visible as a single accent at normal zoom.
    mesh.block((X+.025,-.106,0),(.057,.236,.105),(.41,.32,.204),.018)
    mesh.block((X-.015,.051,0),(.158,.034,.106),(.61,.49,.287),.01)
    return mesh


def reef():
    mesh = Mesh("reef_platform")
    # Eroded ledges have unbroken end points at every corner. The profile
    # bulges at the waterline with a dark seam under the top layer of shale.
    cuts = [-.5, -.341, -.209, .051, .27, .361, .5]
    rings = []
    for y, d, k in [(-HEIGHT-.055,0,0),(-.401,.074,1),(-.29,.038,1),
                     (-.222,-.025,1),(-.18,.016,1),(-.093,.019,0),(0,0,0)]:
        ring = []
        for u, z in enumerate(cuts):
            x = X if abs(z) == .5 else X + d + (.012,-.018,.031,-.023,.005,.017)[u]
            ring.append((x, y + k*(0,.023,.035,-.019,-.03,.006,0)[u], z))
        rings.append(ring)
    for i, (a,b) in enumerate(zip(rings, rings[1:])):
        base = tint((.395,.466,.40), (.54,.85,1.21,.51,.96,.60)[i])
        for u, tone in enumerate((.86,.96,1.04,.89,1.05,.9)):
            mesh.face([a[u],a[u+1],b[u+1],b[u]], tint(base, tone), OUTWARD)
    cornice(mesh, (.64,.62,.45), (-.5,-.185,.292,.5))
    for z, bottom, width in [(-.29,-.195,.04),(-.237,-.3,.024),(.34,-.151,.052)]:
        mesh.tri((X+.055,-.037,z-width),(X+.06,-.057,z+width),
                 (X+.05,bottom,z-.023),(.33,.41,.193),OUTWARD)
    return mesh


def main():
    path = OUT / "manifest.json"
    manifest = json.loads(path.read_text())
    entries = {model["file"]: model for model in manifest["models"]}
    for mesh in [keep(), reef()]:
        model = mesh.save()
        entries[model["file"]] = model
        print(mesh.name, model["triangles"], model["bytes"])
    manifest["models"] = list(entries.values())
    manifest["total_triangles"] = sum(m["triangles"] for m in entries.values())
    manifest["total_glb_bytes"] = sum(m["bytes"] for m in entries.values())
    path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False)+"\n")


if __name__ == "__main__":
    main()
