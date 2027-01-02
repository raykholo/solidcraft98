//! The drawn screen in a window of any size: whole-number scaling in the
//! screen's own pixels, centred on the teal desktop.
use sc98_pixels::{app::Layout, framebuffer::Color};

/// The system's window has a title bar, so the drawn one on top stays out.
pub const TITLE_ROWS: usize = 22;
const DESKTOP: u32 = 0x00_80_80;

/// Size of the picture before scaling.
pub fn picture(layout: Layout) -> (usize, usize) {
    let (w, h) = layout.size();
    (w, h - TITLE_ROWS)
}
/// The largest whole-number scale that fits, at least 1.
pub fn whole_scale(room: (usize, usize), layout: Layout) -> usize {
    let (w, h) = picture(layout);
    (room.0 / w).min(room.1 / h).max(1)
}

pub struct Canvas {
    layout: Layout,
    size: (usize, usize),
    scale: usize,
    left: isize,
    top: isize,
    pub pixels: Vec<u32>,
}
impl Canvas {
    pub fn new(layout: Layout) -> Self {
        let mut canvas = Self {
            layout,
            size: (0, 0),
            scale: 1,
            left: 0,
            top: 0,
            pixels: Vec::new(),
        };
        canvas.resize((1, 1));
        canvas
    }
    pub fn size(&self) -> (usize, usize) {
        self.size
    }
    pub fn scale(&self) -> usize {
        self.scale
    }
    /// True when the size is new and the picture has to be drawn again.
    pub fn resize(&mut self, size: (usize, usize)) -> bool {
        let size = (size.0.max(1), size.1.max(1));
        if size == self.size {
            return false;
        }
        let (w, h) = picture(self.layout);
        self.size = size;
        self.scale = whole_scale(size, self.layout);
        self.left = (size.0 as isize - (w * self.scale) as isize) / 2;
        self.top = (size.1 as isize - (h * self.scale) as isize) / 2;
        self.pixels = vec![DESKTOP; size.0 * size.1];
        true
    }
    pub fn draw(&mut self, screen: &[u16]) {
        let (w, h) = picture(self.layout);
        let (width, height) = (self.size.0 as isize, self.size.1 as isize);
        let scale = self.scale as isize;
        let mut line = vec![0u32; w * self.scale];
        // Columns of the scaled picture that are inside the window.
        let from = (-self.left).max(0);
        let to = (line.len() as isize).min(width - self.left);
        for y in 0..h {
            let source = &screen[(y + TITLE_ROWS) * w..][..w];
            for (out, &pixel) in line.chunks_exact_mut(self.scale).zip(source) {
                out.fill(Color(pixel).xrgb());
            }
            for row in 0..scale {
                let at = self.top + y as isize * scale + row;
                if (0..height).contains(&at) && from < to {
                    let start = (at * width + self.left + from) as usize;
                    self.pixels[start..start + (to - from) as usize]
                        .copy_from_slice(&line[from as usize..to as usize]);
                }
            }
        }
    }
    /// The program's pixel under a point of the window. Points beside the
    /// picture give coordinates outside the program's screen.
    pub fn point(&self, x: f32, y: f32) -> (i32, i32) {
        let scale = self.scale as i32;
        (
            (x.floor() as i32 - self.left as i32).div_euclid(scale),
            (y.floor() as i32 - self.top as i32).div_euclid(scale) + TITLE_ROWS as i32,
        )
    }
}
