#!/usr/bin/env python3
"""Compose 13-inch iPad App Store cards from a native iPad Pro 13-inch capture.

The iPhone families are rendered by render-app-store-screenshots.py. This module reuses its copy, card order,
background and fireworks helpers, and adds the iPad's own card layout: the 2064x2752 portrait display, six cards per
locale, with iPad's extra large widget on the widget card.
"""
import argparse
import importlib.util
import json
from pathlib import Path
import re

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location('base_renderer', ROOT / 'scripts/render-app-store-screenshots.py')
base = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(base)

# Portrait display size in pixels, as App Store Connect accepts it for 13-inch iPad.
SIZE = (2064, 2752)
FAMILY = 'ipad-13'
DEVICE = 'iPad-Pro-13-inch-M5'
SCALE = 2
# A full iPad shot takes about half a second, so the capture takes every other fireworks frame of the iPhone's list.
FIREWORKS_FRAMES = (1500, 1900, 2300)
FIREWORKS = base.FIREWORKS
# UITestWidgetPreview's sizes in points: a 6.3-inch iPhone's, and an 11-inch iPad's extra large one.
WIDGET_POINTS = {**base.WIDGET_POINTS, 'widget-extraLarge': (715, 342)}
# The widget card shows four sizes on iPad; the other lines are the iPhone cards' own.
WIDGET_BODY = {'en': 'Four sizes for your family and pets.', 'ru': 'Четыре размера для семьи и питомцев.'}

# Card layout in display pixels. TEXT has the base renderer's shape. A device is (native input, centre x, width, tilt in
# degrees, top of the untilted frame); None for the width fits the whole device between its top and FULL_BOTTOM.
TEXT = {'left': 150, 'kicker': (170, 52), 'title': (262, 150, 24, 1764), 'body': (690, 60, 16, 1764)}
CARDS = [
    [('mosaic', 1032, None, 0, 840)],
    [('mia', 1032, 1340, -3, 860)],
    [('leo', 1032, 1340, 3, 860)],
    [('editor', 1032, None, 0, 840)],
    [('teddy', 700, 1080, -6, 900), ('mango', 1350, 1180, 4, 1080)],
    [('widgets', 1032, None, 0, 840)],
]
FULL_BOTTOM = 2680
# The bezel and the outer and screen corner radii, as shares of the frame's width.
BEZEL, CORNER, SCREEN_CORNER = .026, .045, .019
# Faux Home Screen, in points: widget scale, column gap, and the top of the extra large widget above the large one
# with the medium and small ones stacked beside it; the grid is centred across and down the screen.
HOME_SCREEN = {'scale': 1.25, 'gap': 30}


def copy_for(locale, index):
    title, body = base.COPY[locale][index]
    return title, WIDGET_BODY[locale] if index == base.WIDGETS else body


def marketing_copy(image, locale, index):
    base.draw_copy(image, locale, copy_for(locale, index), TEXT, SIZE)


def full_width(screenshot, top):
    """The frame width whose whole screen fits between `top` and FULL_BOTTOM."""
    return round((FULL_BOTTOM - top) / ((1 - 2 * BEZEL) * screenshot.height / screenshot.width + 2 * BEZEL))


def device(image, screenshot, center_x, width, angle, top):
    """Draw a framed iPad screen: an even bezel and rounded display corners, with no notch or island."""
    width = width or full_width(screenshot, top)
    border = round(width * BEZEL)
    inner_width = width - border * 2
    inner_height = round(inner_width * screenshot.height / screenshot.width)
    height = inner_height + border * 2
    frame = Image.new('RGBA', (width, height), '#080b0e')
    ImageDraw.Draw(frame).rounded_rectangle((0, 0, width - 1, height - 1), radius=width * CORNER,
                                          fill='#080b0e', outline='#5b5d60', width=max(2, border // 6))
    inner_size = (inner_width, inner_height)
    screen = screenshot.resize(inner_size, Image.Resampling.LANCZOS)
    screen.putalpha(base.rounded_mask(inner_size, width * SCREEN_CORNER))
    frame.alpha_composite(screen, (border, border))
    frame.putalpha(base.rounded_mask(frame.size, width * CORNER))
    # The blurred shadow gets its own padding, so its edge is never cut off at the frame's bounds.
    return base.place(image, frame, center_x, top + height / 2, angle, blur=45, drop=40, pad=135)


def widget_layout():
    """Each widget's place on the faux Home Screen, in pixels: (name, left, top, width)."""
    scale, gap = HOME_SCREEN['scale'], HOME_SCREEN['gap'] * HOME_SCREEN['scale']
    column = WIDGET_POINTS['widget-large'][0] * scale
    grid = column * 2 + gap
    extra_large = WIDGET_POINTS['widget-extraLarge'][1] * grid / WIDGET_POINTS['widget-extraLarge'][0]
    large = WIDGET_POINTS['widget-large'][1] * scale
    left = (SIZE[0] / SCALE - grid) / 2
    top = (SIZE[1] / SCALE - extra_large - gap - large) / 2
    second = top + extra_large + gap
    medium = WIDGET_POINTS['widget-medium'][1] * scale
    places = [('widget-extraLarge', left, top, grid), ('widget-large', left, second, column),
              ('widget-medium', left + column + gap, second, column),
              ('widget-small', left + column + gap, second + medium + gap, WIDGET_POINTS['widget-small'][0] * scale)]
    return [(name, round(x * SCALE), round(y * SCALE), round(width * SCALE)) for name, x, y, width in places]


def widget_screen(inputs):
    """A faux Home Screen holding the four real widget captures; the status bar stays empty."""
    screen = base.home_screen(SIZE)
    for name, left, top, card_width in widget_layout():
        image = inputs[name][0]
        card = image.resize((card_width, round(image.height * card_width / image.width)), Image.Resampling.LANCZOS)
        # Widget corners are 24 pt at native size.
        card.putalpha(base.rounded_mask(card.size, 24 * SCALE * card_width / (WIDGET_POINTS[name][0] * SCALE)))
        screen.alpha_composite(card, (left, top))
    return screen


def compose_image(inputs, locale, index):
    base.SIZE = SIZE
    image = base.background(index)
    marketing_copy(image, locale, index)
    for name, center_x, width, angle, top in CARDS[index]:
        if name == 'widgets':
            screen = widget_screen(inputs)
        elif name == 'leo':
            screen = base.leo(inputs)
        else:
            screen = inputs[name][0]
        device(image, screen, center_x, width, angle, top)
    return image.convert('RGB')


def read_capture(directory, fireworks):
    """Validate the iPad run's metadata and read its native inputs, per store locale."""
    for locale, delay in fireworks.items():
        if delay not in FIREWORKS_FRAMES:
            raise ValueError(f'{locale}: the iPad capture shoots fireworks only at {FIREWORKS_FRAMES} ms, not {delay}')
    metadata = json.loads((directory / 'metadata.json').read_text())
    if not re.fullmatch('[0-9a-f]{40}', metadata['head_sha']):
        raise ValueError('Capture metadata needs the full source head SHA')
    if (metadata['device'], metadata['family']) != (DEVICE, FAMILY):
        raise ValueError('Use an independently captured native 13-inch iPad Pro run')
    if (metadata['native_width'], metadata['native_height']) != SIZE:
        raise ValueError('Native capture dimensions do not match the 13-inch iPad display')
    return metadata, {store: base.native_inputs(directory, locale, fireworks[locale], SIZE, WIDGET_POINTS, SCALE)
                      for locale, store in base.LOCALES}


def compose(capture, output, retained=None, fireworks=None):
    base.compose_family(Path(__file__), read_capture, compose_image, capture, output, retained, fireworks)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('capture', type=Path, help='Capture directory of the iPad Pro 13-inch run')
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--retain', type=Path, help='Copy the native inputs here (marketing/app-store/native-captures/<slug>)')
    parser.add_argument('--fireworks', type=base.fireworks_choice, default=None,
                        help=f'Fireworks frame in ms after the swipe, e.g. 1500 or en=1500,ru=1900 (default {FIREWORKS}; '
                             f'shot: {", ".join(map(str, FIREWORKS_FRAMES))})')
    args = parser.parse_args()
    compose(args.capture.resolve(), args.output.resolve(), args.retain and args.retain.resolve(), args.fireworks)
