// 3D printed base case for the LED cube controller board.
//
// The case is the same size as a cube layer board (148 x 148 mm, 4 mm corner
// radius), so it reads as the bottom of the cube. Two parts:
//
//   base  floor, walls and four bosses for M2 heat-set inserts. The bosses sit
//         under the controller's mounting holes (the same 90 mm square as the
//         cube layers' holes). The 20 mm M2 male-female standoffs of the first
//         cube layer screw down through the controller into these inserts,
//         clamping the board, so the whole stack is anchored to the case.
//   lid   a plate that sits on the walls, just below cube layer 1, with
//         clearance holes for those standoffs. Held by four M2 countersunk
//         screws into heat-set inserts in the corner posts.
//
// Cut-outs (positions from Hardware/controller/controller.kicad_pcb):
//   -X wall  two guide sleeves for the banana sockets J1 (+, red) and J2 (-, black)
//   +X wall  slot for a micro-USB cable to the Pico
//   +Y wall  notch at the top of the wall for ribbon cables to J6/J7/J3
//
// Coordinates: origin at the centre of the case on the inside floor, X to the
// right and Y away from the viewer as seen in the KiCad editor (KiCad Y flipped).
//
// Export (from the repository root):
//   openscad -D 'part="base"' -o Hardware/case/output/case-base.stl Hardware/case/led-cube-case.scad
//   openscad -D 'part="lid"'  -o Hardware/case/output/case-lid.stl  Hardware/case/led-cube-case.scad
// part = "assembly" shows both parts with stand-ins for the boards.
// part = "base_in_place" / "lid_in_place" export the parts unmoved, with the
// origin at the controller centre and z = 0 on the inside floor (board
// underside at z = boss_h). Hardware/3D/assemble_cube_case.py uses these.

part = "assembly"; // [base, lid, assembly, base_in_place, lid_in_place]
show_lid = true;   // assembly view only

/* [Outline: match the cube layer board] */
case_size     = 148;   // cube layer board is 148 x 148 mm
corner_r      = 4;     // cube layer board corner radius
wall          = 2.4;
floor_t       = 2.0;
lid_t         = 2.0;

/* [Board stack] */
hole_pitch    = 90;    // M2 mounting holes, square, centred (both boards)
board_size    = 100;   // controller board
pcb_t         = 1.6;
boss_h        = 6.0;   // floor to underside of controller (THT pins stick out ~2 mm)
standoff_len  = 20;    // controller top to cube layer 1 underside
layer_gap     = 1.0;   // air gap between the lid and cube layer 1

/* [Fasteners] */
insert_d      = 3.2;   // hole for an M2 heat-set insert (check your inserts)
insert_depth  = 4.5;
boss_d        = 7.5;
standoff_clear_d = 5.6; // lid holes: 4 mm A/F hex standoff is 4.6 mm across corners
post_size     = 8;     // corner posts carrying the lid screws
lid_screw_d   = 2.3;   // M2 clearance
lid_csk_d     = 4.4;   // M2 countersunk head

/* [Cut-outs] */
banana_hole_d = 12.5;  // banana plug body
banana_sleeve_wall = 1.5;
usb_slot_w    = 13;    // micro-USB cable overmould
usb_slot_h    = 9;
cable_notch_w = 44;    // ribbon cables to J6/J7
cable_notch_depth = 8;
feet_d        = 10.5;  // recesses for stick-on rubber feet; 0 to remove
feet_depth    = 1.0;

$fn = 64;

// ---- derived ---------------------------------------------------------------

half      = case_size / 2;
inner     = half - wall;                     // inside face of the walls
board_z   = boss_h;                          // underside of the controller
board_top = boss_h + pcb_t;
layer1_z  = board_top + standoff_len;        // underside of cube layer 1
wall_h    = layer1_z - layer_gap - lid_t;    // top of walls, from inside floor
hole_off  = hole_pitch / 2;

// Controller centre in KiCad is (150, 95); case coordinates = (x-150, 95-y).
function kicad(x, y) = [x - 150, 95 - y];

banana_pos = [kicad(116, 110.08), kicad(116, 126.08)];  // J1 (+), J2 (-)
banana_face_x = 88.5 - 150;                  // front face of the sockets
banana_axis_z = board_top + 6.15;            // sockets are 12 x 12.3 mm bodies
usb_y     = kicad(174.03, 122.575)[1];        // Pico A1, USB at the +X end
usb_z     = board_top + 1.0 + 1.4;            // Pico PCB + half the connector
cable_notch_x = kicad(150.9, 0)[0];           // middle of J7 .. J6

post_c    = inner - post_size / 2;            // corner post centre

// ---- helpers ---------------------------------------------------------------

module rounded_square(size, r) {
    offset(r) square(size - 2 * r, center = true);
}

// A circle with a 45 degree point on top, so horizontal holes print without
// support.
module teardrop2d(r) {
    hull() {
        circle(r);
        polygon([[-r * sin(45), r * cos(45)], [0, r / cos(45)], [r * sin(45), r * cos(45)]]);
    }
}

// Teardrop hole along X, from x = x0 to x = x1.
module teardrop_x(r, x0, x1, y, z) {
    translate([x0, y, z]) rotate([90, 0, 90]) linear_extrude(x1 - x0) teardrop2d(r);
}

// ---- base ------------------------------------------------------------------

module shell() {
    difference() {
        translate([0, 0, -floor_t])
            linear_extrude(floor_t + wall_h) rounded_square(case_size, corner_r);
        linear_extrude(wall_h + 1) rounded_square(case_size - 2 * wall, max(corner_r - wall, 0.5));
    }
}

module boss() {
    difference() {
        union() {
            cylinder(d = boss_d, h = boss_h);
            cylinder(d1 = boss_d + 4, d2 = boss_d, h = 2);   // fillet to the floor
        }
        translate([0, 0, boss_h - insert_depth]) cylinder(d = insert_d, h = insert_depth + 0.01);
    }
}

module corner_post() {
    difference() {
        translate([-post_size / 2, -post_size / 2, 0]) cube([post_size, post_size, wall_h]);
        translate([0, 0, wall_h - insert_depth]) cylinder(d = insert_d, h = insert_depth + 0.01);
    }
}

module banana_sleeves() {
    r_out = banana_hole_d / 2 + banana_sleeve_wall;
    for (p = banana_pos)
        hull() {   // sleeve, with a web down to the floor so it prints without support
            teardrop_x(r_out, -inner - 0.01, banana_face_x - 1, p[1], banana_axis_z);
            translate([-inner - 0.01, p[1] - r_out, 0]) cube([banana_face_x - 1 + inner, 2 * r_out, 1]);
        }
}

module base_cutouts() {
    // banana plug holes through wall and sleeves
    for (p = banana_pos)
        teardrop_x(banana_hole_d / 2, -half - 1, banana_face_x, p[1], banana_axis_z);

    // polarity marks engraved in the outside of the -X wall, below the holes
    for (i = [0, 1])
        translate([-half + 0.6, banana_pos[i][1], banana_axis_z - banana_hole_d / 2 - 3.5])
            rotate([90, 0, -90]) linear_extrude(1)
                text(i == 0 ? "+" : "-", size = 5, halign = "center", valign = "center",
                     font = "Liberation Sans:style=Bold");

    // micro-USB cable slot
    translate([inner - 1, usb_y - usb_slot_w / 2, usb_z - usb_slot_h / 2])
        cube([wall + 2, usb_slot_w, usb_slot_h]);

    // cable notch at the top of the back wall
    translate([cable_notch_x - cable_notch_w / 2, inner - 1, wall_h - cable_notch_depth])
        cube([cable_notch_w, wall + 2, cable_notch_depth + 1]);

    // rubber feet recesses
    if (feet_d > 0)
        for (sx = [-1, 1], sy = [-1, 1])
            translate([sx * (half - 14), sy * (half - 14), -floor_t - 0.01])
                cylinder(d = feet_d, h = feet_depth + 0.01);
}

module base() {
    difference() {
        union() {
            shell();
            for (sx = [-1, 1], sy = [-1, 1]) {
                translate([sx * hole_off, sy * hole_off, 0]) boss();
                translate([sx * post_c, sy * post_c, 0]) corner_post();
            }
            banana_sleeves();
        }
        base_cutouts();
    }
}

// ---- lid -------------------------------------------------------------------

// Modelled in place (sitting on the walls); export flips it upside down.
module lid() {
    difference() {
        translate([0, 0, wall_h]) linear_extrude(lid_t) rounded_square(case_size, corner_r);
        for (sx = [-1, 1], sy = [-1, 1]) {
            translate([sx * hole_off, sy * hole_off, wall_h - 1])
                cylinder(d = standoff_clear_d, h = lid_t + 2);
            translate([sx * post_c, sy * post_c, wall_h - 1]) {
                cylinder(d = lid_screw_d, h = lid_t + 2);
                // 90 degree countersink, from the top face
                translate([0, 0, 1 + lid_t - (lid_csk_d - lid_screw_d) / 2])
                    cylinder(d1 = lid_screw_d, d2 = lid_csk_d, h = (lid_csk_d - lid_screw_d) / 2 + 0.01);
            }
        }
    }
}

// ---- stand-ins for the assembly view ----------------------------------------

module boards() {
    // controller
    color("darkgreen", 0.8) translate([0, 0, board_z]) difference() {
        linear_extrude(pcb_t) square(board_size, center = true);
        for (sx = [-1, 1], sy = [-1, 1])
            translate([sx * hole_off, sy * hole_off, -1]) cylinder(d = 2.2, h = 4);
    }
    // banana sockets
    color("red")   translate([banana_face_x, banana_pos[0][1] - 6, board_top]) cube([33, 12, 12.3]);
    color("black") translate([banana_face_x, banana_pos[1][1] - 6, board_top]) cube([33, 12, 12.3]);
    // Pico
    color("green") translate([kicad(147.44, 0)[0], usb_y - 10.5, board_top]) cube([52.3, 21, 3.7]);
    // standoffs
    color("goldenrod") for (sx = [-1, 1], sy = [-1, 1])
        translate([sx * hole_off, sy * hole_off, board_top]) cylinder(d = 4.6, h = standoff_len, $fn = 6);
    // cube layer 1
    color("white", 0.35) translate([0, 0, layer1_z])
        linear_extrude(pcb_t) rounded_square(case_size, corner_r);
}

// ---- output ----------------------------------------------------------------

echo(str("case height ", floor_t + wall_h + lid_t, " mm; walls ", wall_h,
         " mm above the floor; cube layer 1 at ", layer1_z, " mm"));

if (part == "base") {
    translate([0, 0, floor_t]) base();
} else if (part == "lid") {
    translate([0, 0, wall_h + lid_t]) rotate([180, 0, 0]) lid();   // top face on the bed
} else if (part == "base_in_place") {
    base();   // as in the cube: origin at the board centre, z = 0 on the inside floor
} else if (part == "lid_in_place") {
    lid();
} else {
    color("slategray") base();
    if (show_lid) color("lightsteelblue", 0.6) lid();
    boards();
}
