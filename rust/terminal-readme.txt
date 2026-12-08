SolidCraft 98 in a terminal (Embedded Edition)
==============================================

The same program and the same .sc98 parts, drawn in any terminal.

Linux, macOS:  ./sc98
Windows:       sc98.exe   (in Windows Terminal, for the colours)

Or install it with one line, and then just type sc98:
    curl -fsSL https://raykholo.github.io/solidcraft98/install.sh | sh
    irm https://raykholo.github.io/solidcraft98/install.ps1 | iex      (Windows)

    sc98                               the Mounting Plate, to look at
    sc98 --new                         a new part
    sc98 "Samples/Mounting Plate.sc98" open a part
    sc98 --classic                     the 640 x 480 desktop (compact is 320 x 240)
    sc98 --help                        the keys

Make the terminal big, and the font small: 320 x 120 cells shows every
pixel, 160 x 60 an overview. True colour looks best.

R sketches a rectangle, C a circle, E extrudes, V revolves, H drills a hole.
Up and Down pick a feature, Enter edits it, Del deletes it. S shades,
I is isometric, F fits, arrows and the mouse turn it. Ctrl-S saves,
Ctrl-O opens, Ctrl-Q quits. Parts are saved in the current folder.

Parts (.sc98) open in the Windows version and back, byte for byte.
