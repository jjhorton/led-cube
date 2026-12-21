"""Build a FreeCAD model of the full LED cube.

The stack, bottom to top:

    controller PCB
    20 mm M2 standoffs  (one per mounting hole; they carry power and data)
    cube layer 1
    20 mm M2 standoffs
    ...
    cube layer 8

The boards come from STEP files exported by KiCad with the user origin at
0,0 (``kicad-cli pcb export step --user-origin 0x0mm``), so a point at
(x, y) in the KiCad editor sits at (x, -y) in the STEP file. Standoff
positions and board thickness are read from the .kicad_pcb files, and the
cube layers are moved so that their mounting holes sit over the
controller's.

Run headless (no colours, no picture):
    freecadcmd Hardware/3D/assemble_cube.py
Run with the GUI (keeps colours and also saves a PNG), e.g. in CI:
    xvfb-run -a freecad Hardware/3D/assemble_cube.py

Inputs and outputs can be changed with environment variables, see CONFIG.
"""

import math
import os
import re

import FreeCAD as App
import Import
import Part

GUI = App.GuiUp
if GUI:
    import FreeCADGui as Gui
    import ImportGui  # keeps the STEP colours


def env(name, default):
    return os.environ.get(name, default)


ROOT = env("CUBE_REPO_ROOT", os.getcwd())
CONFIG = {
    "cube_pcb": env("CUBE_PCB", os.path.join(ROOT, "Hardware/cube/cube.kicad_pcb")),
    "controller_pcb": env(
        "CONTROLLER_PCB", os.path.join(ROOT, "Hardware/controller/controller.kicad_pcb")
    ),
    "cube_step": env("CUBE_STEP", os.path.join(ROOT, "Hardware/3D/output/cube.step")),
    "controller_step": env(
        "CONTROLLER_STEP", os.path.join(ROOT, "Hardware/3D/output/controller.step")
    ),
    "out_dir": env("OUT_DIR", os.path.join(ROOT, "Hardware/3D/output")),
    "layers": int(env("CUBE_LAYERS", "8")),
    "gap": float(env("STANDOFF_LENGTH", "20.0")),  # mm, board-to-board gap
}

STANDOFF_ACROSS_FLATS = 4.0  # mm, typical M2 hex standoff
STANDOFF_BORE = 2.0  # mm
DOC_NAME = "LEDCube"


def log(msg):
    App.Console.PrintMessage("[assemble_cube] %s\n" % msg)


# --- reading the KiCad boards ----------------------------------------------

def read_pcb(path):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    m = re.search(r"\(general\s*\(thickness\s+([-\d.]+)\)", text)
    thickness = float(m.group(1)) if m else 1.6
    holes = [
        (float(x), float(y))
        for x, y in re.findall(
            r'\(footprint\s+"MountingHole:[^"]*".*?\(at\s+([-\d.]+)\s+([-\d.]+)',
            text,
            re.S,
        )
    ]
    if not holes:
        raise RuntimeError("no MountingHole footprints found in %s" % path)
    # KiCad Y points down, STEP Y points up.
    holes = [(x, -y) for x, y in holes]
    return thickness, holes


def centroid(points):
    return (
        sum(p[0] for p in points) / len(points),
        sum(p[1] for p in points) / len(points),
    )


# --- building the model ----------------------------------------------------

def import_step(doc, path, part_name):
    """Import a STEP file and put everything it creates into one App::Part."""
    if not os.path.exists(path):
        raise RuntimeError("STEP file not found: %s" % path)
    before = set(o.Name for o in doc.Objects)
    (ImportGui if GUI else Import).insert(path, doc.Name)
    new = [o for o in doc.Objects if o.Name not in before]
    new_names = set(o.Name for o in new)
    # Top-level objects of the import: not contained in another new object.
    tops = [
        o for o in new
        if not any(p.Name in new_names for p in o.InList)
    ]
    part = doc.addObject("App::Part", part_name)
    for o in tops:
        part.addObject(o)
    log("imported %s (%d objects)" % (os.path.basename(path), len(new)))
    return part


def make_standoff_shape(length):
    r = STANDOFF_ACROSS_FLATS / 2 / math.cos(math.radians(30))  # corner radius
    pts = [
        App.Vector(r * math.cos(math.radians(60 * i)), r * math.sin(math.radians(60 * i)), 0)
        for i in range(7)
    ]
    hexagon = Part.Face(Part.makePolygon(pts)).extrude(App.Vector(0, 0, length))
    bore = Part.makeCylinder(STANDOFF_BORE / 2, length)
    return hexagon.cut(bore)


def build():
    cfg = CONFIG
    t_ctrl, ctrl_holes = read_pcb(cfg["controller_pcb"])
    t_cube, cube_holes = read_pcb(cfg["cube_pcb"])
    log("controller: %.2f mm, holes %s" % (t_ctrl, ctrl_holes))
    log("cube layer: %.2f mm, holes %s" % (t_cube, cube_holes))
    if len(ctrl_holes) != len(cube_holes):
        log("WARNING: hole counts differ (%d vs %d)" % (len(ctrl_holes), len(cube_holes)))

    cx, cy = centroid(ctrl_holes)
    kx, ky = centroid(cube_holes)
    dx, dy = cx - kx, cy - ky  # moves cube holes onto controller holes
    log("cube layer offset: dx=%.3f dy=%.3f" % (dx, dy))

    if GUI:  # keep the navigation cube out of the saved picture
        App.ParamGet("User parameter:BaseApp/Preferences/View").SetBool("ShowNaviCube", False)

    doc = App.newDocument(DOC_NAME)

    controller = import_step(doc, cfg["controller_step"], "Controller")
    controller.Label = "Controller"

    layer_src = import_step(doc, cfg["cube_step"], "CubeLayer")
    layer_src.Label = "CubeLayer (source)"
    layer_src.Visibility = False

    pitch = cfg["gap"] + t_cube
    layers = doc.addObject("App::Part", "CubeLayers")
    layers.Label = "Cube layers"
    layer_objs = []
    for n in range(cfg["layers"]):
        z = t_ctrl + cfg["gap"] + n * pitch  # bottom face of this layer
        link = doc.addObject("App::Link", "Layer%d" % (n + 1))
        link.LinkedObject = layer_src
        link.Placement = App.Placement(App.Vector(dx, dy, z), App.Rotation())
        link.Label = "Layer %d" % (n + 1)
        layers.addObject(link)
        layer_objs.append(link)

    # Standoffs: from the top of each board up to the bottom of the next.
    standoff_shape = make_standoff_shape(cfg["gap"])
    standoff_src = doc.addObject("Part::Feature", "Standoff")
    standoff_src.Shape = standoff_shape
    standoff_src.Label = "Standoff M2x%g (source)" % cfg["gap"]
    standoff_src.Visibility = False

    standoffs = doc.addObject("App::Part", "Standoffs")
    standoffs.Label = "Standoffs"
    count = 0
    for level in range(cfg["layers"]):
        z = t_ctrl + level * pitch  # top surface of the board below
        for i, (hx, hy) in enumerate(ctrl_holes):
            link = doc.addObject("App::Link", "Standoff_L%d_%d" % (level + 1, i + 1))
            link.LinkedObject = standoff_src
            link.Placement = App.Placement(App.Vector(hx, hy, z), App.Rotation())
            standoffs.addObject(link)
            count += 1
    log("placed %d layers and %d standoffs" % (cfg["layers"], count))

    doc.recompute()

    if GUI:
        brass = (0.80, 0.65, 0.25)
        standoff_src.ViewObject.ShapeColor = brass
        for o in standoffs.Group:
            o.ViewObject.Visibility = True
        layer_src.ViewObject.Visibility = False
        standoff_src.ViewObject.Visibility = False

    os.makedirs(cfg["out_dir"], exist_ok=True)
    fcstd = os.path.join(cfg["out_dir"], "led-cube-assembly.FCStd")
    step = os.path.join(cfg["out_dir"], "led-cube-assembly.step")
    doc.saveAs(fcstd)
    log("saved %s" % fcstd)
    Import.export([controller, layers, standoffs], step)
    log("saved %s" % step)

    if GUI:
        view = Gui.getDocument(doc.Name).activeView()
        view.viewIsometric()
        view.fitAll()
        png = os.path.join(cfg["out_dir"], "led-cube-assembly.png")
        view.saveImage(png, 1600, 1600, "White")
        log("saved %s" % png)


def main():
    try:
        build()
        status = 0
    except Exception as e:  # make CI fail loudly
        import traceback
        traceback.print_exc()
        App.Console.PrintError("[assemble_cube] FAILED: %s\n" % e)
        status = 1
    # The FreeCAD GUI does not exit by itself after running a script.
    os._exit(status)


main()
