"""Build the FreeCAD model of the LED cube with its 3D printed base case.

This is assemble_cube.py with CUBE_WITH_CASE=1: the same board stack, plus
the case base and lid from Hardware/case/led-cube-case.scad, placed around
the controller. It writes led-cube-with-case.FCStd, .step and (with the GUI)
.png to Hardware/3D/output, so the PCB-only led-cube-assembly.* outputs and
the README preview are not touched.

The case parts are exported from the .scad file with OpenSCAD
(part="base_in_place" and part="lid_in_place") into the output folder, unless
up-to-date copies are already there. If FreeCAD cannot run OpenSCAD itself
(for example the FreeCAD snap), export them first:

    openscad -D 'part="base_in_place"' -o Hardware/3D/output/case-base-in-place.stl Hardware/case/led-cube-case.scad
    openscad -D 'part="lid_in_place"'  -o Hardware/3D/output/case-lid-in-place.stl  Hardware/case/led-cube-case.scad

Run headless:
    freecadcmd Hardware/3D/assemble_cube_case.py
Run with the GUI (keeps colours and also saves a PNG):
    xvfb-run -a freecad Hardware/3D/assemble_cube_case.py
"""

import os
import runpy

os.environ["CUBE_WITH_CASE"] = "1"
try:
    here = os.path.dirname(os.path.abspath(__file__))
except NameError:  # some FreeCAD versions run scripts without __file__
    here = os.path.join(os.environ.get("CUBE_REPO_ROOT", os.getcwd()), "Hardware/3D")
runpy.run_path(os.path.join(here, "assemble_cube.py"), run_name="__main__")
