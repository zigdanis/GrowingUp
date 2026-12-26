#!/usr/bin/env python3
"""Compose iPhone Duo App Store cards from the outer display's native captures.

The older families are rendered by render-app-store-screenshots.py. This module reuses its capture
reader, copy and background, and adds the foldable's card layout: the folded Duo's outer display,
1398x2034, six cards per locale.
"""
import argparse
from functools import partial
import importlib.util
import json
from pathlib import Path
import re

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location('base_renderer', ROOT / 'scripts/render-app-store-screenshots.py')
base = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(base)

# Outer display size in pixels, as App Store Connect accepts it for iPhone Duo.
SIZE = (1398, 2034)
FAMILY = 'duo-outer'
DEVICE = 'iPhone-Duo'
# The faux Home Screen of the widget card is laid out in points, 3 pixels per point.
WIDGET_POINTS = base.WIDGET_POINTS

# Card layout in reference pixels (the display size), so cards stay exact at 1:1. A device is
# (native input, centre x, width, tilt in degrees) with its top edge in TOPS; the frame's height follows
# the capture's aspect ratio. The person cards bleed off the bottom, with the cut kept above the birthday
# line (about 72% of the screen shows). The mosaic and the edit mode keep controls at the bottom edge, so
# their devices show the whole screen above FULL_BOTTOM. TEXT has the base renderer's shape.
TEXT = {'left': 100, 'kicker': (118, 34), 'title': (185, 104, 14, 1198), 'body': (480, 40, 12, 1198),
        'body_widgets': (462, 40, 12, 1198)}
CARDS = [
    [('mosaic', 699, None, 0)],
    [('mia', 699, 1240, -3)],
    [('leo', 699, 1240, 3)],
    [('editor', 699, None, 0)],
    [('teddy', 580, 1000, -6), ('mango', 800, 1000, 4)],
    [('widgets', 699, 1000, 0)],
]
TOPS = {'mosaic': 580, 'mia': 735, 'leo': 735, 'editor': 580, 'teddy': 640, 'mango': 1010, 'widgets': 545}
FULL_BOTTOM = 1985
# Faux Home Screen, in points: widget scale, the centre of the column left of the 84 pt status column,
# and each widget's top.
HOME_SCREEN = {'scale': .8, 'center': 191, 'tops': (24, 176, 328)}


class Canvas:
    """Reference-pixel coordinates scaled to one display's pixel size."""

    def __init__(self, size, reference=None):
        self.size = size
        self.reference = reference or size

    def sx(self, value):
        return round(value * self.size[0] / self.reference[0])

    def sy(self, value):
        return round(value * self.size[1] / self.reference[1])


def marketing_copy(canvas, image, locale, index, text):
    if index == base.WIDGETS:
        text = {**text, 'body': text['body_widgets']}
    base.draw_copy(image, locale, base.COPY[locale][index], text, canvas.reference)


def full_width(canvas, screenshot, top):
    """The frame width whose whole screen fits between `top` and FULL_BOTTOM; the border is 1.8% of it per side."""
    return round((FULL_BOTTOM - top) / (.964 * screenshot.height / screenshot.width + .036))


def device(canvas, image, screenshot, center_x, width, angle, top):
    """Draw a framed Duo screen: no notch or island, the native capture already holds the status column."""
    if width is None:
        width = full_width(canvas, screenshot, top)
    center_x, width = canvas.sx(center_x), canvas.sx(width)
    border = round(width * .018)
    inner_width = width - border * 2
    inner_height = round(inner_width * screenshot.height / screenshot.width)
    height = inner_height + border * 2
    frame = Image.new('RGBA', (width, height), '#080b0e')
    ImageDraw.Draw(frame).rounded_rectangle((0, 0, width - 1, height - 1), radius=width * .06,
                                          fill='#080b0e', outline='#5b5d60', width=border)
    inner_size = (inner_width, inner_height)
    screen = screenshot.resize(inner_size, Image.Resampling.LANCZOS)
    screen.putalpha(base.rounded_mask(inner_size, inner_width * .05))
    frame.alpha_composite(screen, (border, border))
    frame.putalpha(base.rounded_mask(frame.size, width * .06))
    # The blurred shadow gets its own padding, so its edge is never cut off at the frame's bounds.
    blur = canvas.sx(35)
    base.place(image, frame, center_x, canvas.sy(top) + height // 2, angle, blur, canvas.sy(30), pad=blur * 3)


def widget_screen(canvas, inputs):
    """A faux Home Screen holding the three real widget captures; the status column stays empty."""
    layout = HOME_SCREEN
    screen = base.home_screen(canvas.size)
    for (name, points), top in zip(WIDGET_POINTS.items(), layout['tops']):
        card_width = round(points[0] * 3 * layout['scale'])
        image = inputs[name][0]
        card = image.resize((card_width, round(image.height * card_width / image.width)), Image.Resampling.LANCZOS)
        card.putalpha(base.rounded_mask(card.size, 24 * 3 * layout['scale']))
        screen.alpha_composite(card, (round(layout['center'] * 3 - card_width / 2), top * 3))
    return screen


def compose_image(canvas, inputs, locale, index):
    base.SIZE = SIZE
    image = base.background(index)
    marketing_copy(canvas, image, locale, index, TEXT)
    for name, center_x, width, angle in CARDS[index]:
        if name == 'widgets':
            screen = widget_screen(canvas, inputs)
        elif name == 'leo':
            screen = base.leo(inputs)
        else:
            screen = inputs[name][0]
        device(canvas, image, screen, center_x, width, angle, TOPS[name])
    return image.convert('RGB')


def read_capture(directory, fireworks):
    """Validate the outer run's metadata and read its native inputs, per locale."""
    metadata = json.loads((directory / 'metadata.json').read_text())
    if not re.fullmatch('[0-9a-f]{40}', metadata['head_sha']):
        raise ValueError('Capture metadata needs the full source head SHA')
    if (metadata['device'], metadata['family']) != (DEVICE, FAMILY):
        raise ValueError('Use an independently captured native iPhone Duo outer-display run')
    if (metadata['native_width'], metadata['native_height']) != SIZE:
        raise ValueError('Native capture dimensions do not match the outer display')
    return metadata, {store: base.native_inputs(directory, locale, fireworks[locale], SIZE, WIDGET_POINTS, 3)
                      for locale, store in base.LOCALES}


def compose(capture, output, retained=None, fireworks=None):
    base.compose_family(Path(__file__), read_capture, partial(compose_image, Canvas(SIZE)), capture, output, retained, fireworks)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('capture', type=Path, help='Capture directory of the folded run')
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--retain', type=Path, help='Copy the native inputs here (marketing/app-store/native-captures/<slug>)')
    parser.add_argument('--fireworks', type=base.fireworks_choice, default=None,
                        help=f'Fireworks frame in ms after the swipe, e.g. 2100 or en=1900,ru=2100 (default {base.FIREWORKS})')
    args = parser.parse_args()
    compose(args.capture.resolve(), args.output.resolve(), args.retain and args.retain.resolve(), args.fireworks)
