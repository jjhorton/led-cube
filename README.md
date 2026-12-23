This product is to create a 8x8x8 RGB Led Cube.

![3D model of the assembled LED cube](Hardware/3D/led-cube-assembly.png)

The 3D model is built automatically by the
[Build Cube 3D Model](.github/workflows/cube-3d.yml) workflow: the controller
board and 8 cube layers are stacked in FreeCAD on 20 mm standoffs, which carry
power and data between the boards. The FreeCAD and STEP files are attached to
each workflow run as the `Cube_3D_Model` artifact.


# Continuous Integration

Hardware Builds
- LED Cube Layers
- Controller Board
- 3D Model (FreeCAD)

Software Builds
- Testing 
- Serial control 


