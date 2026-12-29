# Base case

A 3D printed case for the controller board. It forms the bottom of the cube.

![Case base](case-base.png)

The case is the same size as a cube layer board: 148 × 148 mm with 4 mm corner
radii. It is 28.6 mm tall. It has two parts:

| Part | File | Print orientation |
| --- | --- | --- |
| Base | [`output/case-base.stl`](output/case-base.stl) | floor on the bed, no supports |
| Lid | [`output/case-lid.stl`](output/case-lid.stl) | top face on the bed (the STL is already flipped) |

The model is [`led-cube-case.scad`](led-cube-case.scad) (OpenSCAD). All the
dimensions are parameters at the top of the file.

## How the stack mounts

- The base has four bosses on the 90 mm mounting-hole square. The controller
  and the cube layers both use this square. Each boss takes an **M2 heat-set
  insert** (3.2 mm hole, 4.5 mm deep).
- The controller sits on the bosses, 6 mm above the floor, which leaves room
  for the through-hole pins underneath.
- The first set of **20 mm M2 male–female standoffs** screws down through the
  controller's holes into the inserts. This clamps the board and anchors the
  whole cube to the case. The standoffs still carry power and data, as before.
- The lid sits on the walls 1 mm below cube layer 1. It has 5.6 mm clearance
  holes for those standoffs. Four **M2 countersunk screws** hold it down. They
  go into heat-set inserts in the corner posts.

## Openings

Their positions come from `Hardware/controller/controller.kicad_pcb`:

- **−X wall:** guide sleeves for the banana sockets J1 (+) and J2 (−), marked
  on the outside. The sockets stop about 12 mm inside the wall, so the
  sleeves guide the plug onto the socket.
- **+X wall:** a 13 × 9 mm slot for a micro-USB cable to the Pico. The
  connector is about 22 mm inside the wall, so the cable needs a slim
  overmould that is long enough.
- **+Y wall:** a notch at the top of the wall, for ribbon cables to the GPIO
  headers J6/J7.
- **Underneath:** four 10.5 mm recesses for stick-on rubber feet.

## Assembly

1. Press the M2 heat-set inserts into the four bosses and the four corner posts.
2. Put the controller on the bosses, with the banana sockets towards the
   sleeves.
3. Screw the four 20 mm standoffs through the controller into the boss inserts.
4. Drop the lid over the standoffs. Screw it to the corner posts.
5. Build the cube layers on the standoffs as usual.

## Rebuilding the STLs

```bash
openscad -D 'part="base"' -o Hardware/case/output/case-base.stl Hardware/case/led-cube-case.scad
```

```bash
openscad -D 'part="lid"' -o Hardware/case/output/case-lid.stl Hardware/case/led-cube-case.scad
```

Open the `.scad` file with `part = "assembly"` to see both parts, with stand-ins
for the boards and standoffs.

## In the FreeCAD model

[`Hardware/3D/assemble_cube_case.py`](../3D/assemble_cube_case.py) builds the
assembled cube with this case around the controller. It writes
`led-cube-with-case.FCStd`, `.step` and `.png` to `Hardware/3D/output`. The
PCB-only `led-cube-assembly.*` files and the README picture are left alone.
It uses the `base_in_place` and `lid_in_place` exports of the `.scad` file,
and runs OpenSCAD itself if it can. With the FreeCAD snap it can't, so export
them first:

```bash
for p in base lid; do openscad -D "part=\"${p}_in_place\"" -o Hardware/3D/output/case-$p-in-place.stl Hardware/case/led-cube-case.scad; done
```

```bash
xvfb-run -a freecad Hardware/3D/assemble_cube_case.py
```

CI builds it too and uploads it as the `Cube_3D_Model_With_Case` artifact.
