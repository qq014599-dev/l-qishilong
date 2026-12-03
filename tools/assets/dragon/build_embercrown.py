"""Build the Embercrown's skinned mesh on the shared wyvern animation rig.

Run from the project root with Python 3. The source GLB supplies the rig and
animation curves. The geometry, materials and proportions below are independent.
"""
from argparse import ArgumentParser
from array import array
from collections import defaultdict
from math import atan2, ceil, copysign, cos, exp, floor, pi, sin, sqrt
from pathlib import Path
from random import Random
import json
import struct


SOURCE = Path("assets/Irval_Dragon_Textured.glb")
TARGET = Path("assets/dragons/embercrown.glb")
FLINTSCALE_TARGET = Path("assets/dragons/flintscale.glb")
FACE_JOINTS = {"FaceBridge": ("Head", (0, 11, 90)), "FaceCrown": ("Head", (0, 18, 24)),
               "FaceChin": ("Jaw", (0, -30, 106)), "FaceCheek": ("Jaw", (0, -26, 27))}
HORN_PROFILE = [(23, 28, 4, 17, .79), (42, 38, -10, 15, .80),
                (61, 45, -36, 11, .81), (70, 45, -69, 8.5, .75),
                (72, 53, -96, 5.7, .78), (67, 69, -119, 3.3, .84),
                (56, 87, -134, .24, .77)]


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def mul(vector, factor):
    return tuple(x * factor for x in vector)


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def cross(a, b):
    x, y, z = a
    u, v, w = b
    return y*w - z*v, z*u - x*w, x*v - y*u


def unit(vector):
    return mul(vector, 1 / max(sqrt(dot(vector, vector)), 1e-10))


def mix(a, b, ratio):
    return add(mul(a, 1 - ratio), mul(b, ratio))


def color(hex_value):
    def linear(value):
        return value / 12.92 if value < .04045 else ((value + .055) / 1.055) ** 2.4
    return tuple(linear(int(hex_value[i:i+2], 16) / 255) for i in (0, 2, 4))


def blend_weights(a, b, ratio):
    result = defaultdict(float)
    for weights, scale in ((a, 1 - ratio), (b, ratio)):
        for bone, weight in weights.items():
            result[bone] += weight * scale
    return result


def smooth(low, high, x):
    t = max(0., min(1., (x - low) / (high - low)))
    return t * t * (3 - 2 * t)


def bump(x, center, width):
    t = (x - center) / width
    return exp(-t * t)


def window(x, start, rise, fall, stop):
    return smooth(start, rise, x) * (1 - smooth(fall, stop, x))


def section_at(sections, distances, index, t):
    """Cubic Hermite interpolation with derivatives weighted by section spacing."""
    a, b = sections[index:index + 2]
    i0, i3 = max(0, index - 1), min(index + 2, len(sections) - 1)
    p, q = sections[i0], sections[i3]
    span = distances[index + 1] - distances[index]
    left = span / (distances[index + 1] - distances[i0])
    right = span / (distances[i3] - distances[index])
    t2, t3 = t * t, t * t * t

    def interpolate(p0, u, v, p3):
        m = (v - p0) * left
        n = (p3 - u) * right
        value = (2*t3 - 3*t2 + 1)*u + (t3 - 2*t2 + t)*m + (-2*t3 + 3*t2)*v + (t3 - t2)*n
        slope = (6*t2 - 6*t)*(u - v) + (3*t2 - 4*t + 1)*m + (3*t2 - 2*t)*n
        return value, slope

    center, derivative = zip(*(interpolate(*values) for values in zip(p[0], a[0], b[0], q[0])))
    radii = [max(.12, interpolate(p[k], a[k], b[k], q[k])[0]) for k in range(1, 4)]
    return center, *radii, unit(derivative)


def scales(row_position, around, columns):
    """Shape shallow overlapping scales on a continuous, staggered grid."""
    v = row_position + .17 * cos(around * 8 * pi) + .11 * sin(around * 14 * pi + row_position * .33)
    row = floor(v)
    u = around * columns + .5 * row + .14 * sin(row_position * .71 + around * 12 * pi)
    segment = floor(u)
    cell = (segment - row // 2) % columns
    variation = ((row * 283 + cell * 571) ^ (cell * row * 97)) % 103 / 103
    across = (u - segment - .5) * 2.17
    along = (v - row - .5) * 2.17
    margin = sqrt(across * across + along * along * (.86 + .14 * abs(along)))
    bevel = 1 - smooth(.46, 1.04, margin)
    overlap = smooth(-.92, .44, along)
    relief = bevel * (.29 + .51 * overlap) * (.83 + .31 * variation)
    tone = -.052 + bevel * (.084 + .063 * variation + .046 * overlap)
    return relief, tone


class Surface:
    def __init__(self):
        self.positions = []
        self.colors = []
        self.weights = []
        self.uvs = []
        self.triangles = []

    def vertex(self, point, paint, weights, uv=(0., 0., 0)):
        index = len(self.positions)
        self.positions.append(point)
        self.colors.append(paint)
        self.weights.append(weights)
        self.uvs.append(uv)
        return index

    def quad(self, a, b, c, d):
        self.triangles.extend(((a, b, c), (a, c, d)))


class DragonMesh:
    def __init__(self, bones, textured=False):
        self.bones = bones
        self.surfaces = defaultdict(Surface)
        self.random = Random(57)
        self.textured = textured

    def point(self, bone, x=0, y=0, z=0):
        return add(self.bones[bone], (x, y, z))

    def tube(self, material, rings, top, bottom, sides=12, relief=.05):
        # Each ring is a center, two radii and skin weights. Shared rings
        # carry the bend across joints rather than separating at the seams.
        mesh = self.surfaces[material]
        start = len(mesh.positions)
        distance = 0.
        period = 2 if material == "Hide" else 1
        for i, (center, width, depth, weights) in enumerate(rings):
            if i:
                step = sub(center, rings[i - 1][0])
                distance += sqrt(dot(step, step))
            tangent = unit(sub(rings[min(i + 1, len(rings) - 1)][0], rings[max(i - 1, 0)][0]))
            right = sub((1, 0, 0), mul(tangent, tangent[0]))
            if dot(right, right) < .04:
                right = sub((0, 0, 1), mul(tangent, tangent[2]))
            right = unit(right)
            up = cross(tangent, right)
            for side in range(sides):
                theta = 2 * pi * side / sides
                ripple = 1 + relief * sin(side * 4.73 + i * .9)
                point = add(center, add(mul(right, cos(theta) * width * ripple),
                                        mul(up, sin(theta) * depth * ripple)))
                paint = mul(mix(bottom, top, .5 + .5 * sin(theta)), self.random.uniform(.83, 1.17))
                mesh.vertex(point, paint, weights, (period * side / sides, distance / 103, period))
        for ring in range(len(rings) - 1):
            for side in range(sides):
                a = start + ring * sides + side
                b = start + ring * sides + (side + 1) % sides
                mesh.quad(a, b, b + sides, a + sides)
        for ring, reverse in ((0, True), (len(rings) - 1, False)):
            center, _, _, weights = rings[ring]
            distance_uv = mesh.uvs[start + ring * sides][1]
            cap = mesh.vertex(center, bottom, weights, (0., distance_uv, 0))
            for side in range(sides):
                a = start + ring * sides + side
                b = start + ring * sides + (side + 1) % sides
                mesh.triangles.append((cap, b, a) if reverse else (cap, a, b))

    def horn(self, bone, controls, root, tip, material="Ivory", sides=9):
        self.tube(material, [(self.point(bone, *offset), width, width * depth, {bone: 1})
                             for offset, width, depth in controls], tip, root, sides)

    def strand(self, names, widths, top, bottom, material="Hide", sides=12):
        self.tube(material, [(self.point(bone), width, depth, {bone: 1})
                             for bone, (width, depth) in zip(names, widths)],
                  top, bottom, sides)

    def sculpt(self, material, sections, detail, sides, spacing, exponent=1.0):
        """Sweep interpolated anatomical cross sections and sculpt their surface."""
        mesh = self.surfaces[material]
        start = len(mesh.positions)
        distances = [0.0]
        for before, after in zip(sections, sections[1:]):
            delta = sub(after[0], before[0])
            distances.append(distances[-1] + sqrt(dot(delta, delta)))
        row = 0
        period = 3 if material == "SculptedSkin" else 1
        tile_length = 111 if material == "SculptedSkin" else 95
        for i in range(len(sections) - 1):
            span = distances[i + 1] - distances[i]
            step = spacing(sections[i][0], sections[i + 1][0]) if callable(spacing) else spacing
            count = max(2, ceil(span / step))
            for k in range(count + int(i == len(sections) - 2)):
                t = k / count
                center, width, upper, lower, tangent = section_at(sections, distances, i, t)
                axis = (0, 0, 1) if abs(tangent[0]) > .96 else (1, 0, 0)
                right = unit(sub(axis, mul(tangent, dot(tangent, axis))))
                up = cross(tangent, right)
                weights = blend_weights(sections[i][4], sections[i + 1][4], t)
                distance = distances[i] + t * span
                for j in range(sides):
                    theta = 2 * pi * j / sides
                    x, y = cos(theta), sin(theta)
                    radial, vertical, paint = detail(center, theta, distance, width, upper, lower)
                    dx = copysign(abs(x) ** exponent, x) * width + x * radial
                    dy = copysign(abs(y) ** exponent, y) * (upper if y >= 0 else lower)
                    point = add(center, add(mul(right, dx), mul(up, dy + vertical)))
                    mesh.vertex(point, paint, weights, (period * j / sides, distance / tile_length, period))
                    if row > 0:
                        a = start + (row - 1) * sides + j
                        b = start + (row - 1) * sides + (j + 1) % sides
                        mesh.quad(a, b, b + sides, a + sides)
                row += 1
        for ring, section, reverse in ((0, sections[0], True), (row - 1, sections[-1], False)):
            a = start + ring * sides
            cap = mesh.vertex(section[0], mesh.colors[a], section[4], (0., mesh.uvs[a][1], 0))
            for j in range(sides):
                b, c = a + j, a + (j + 1) % sides
                mesh.triangles.append((cap, c, b) if reverse else (cap, b, c))

    def anatomy(self):
        dark, ridge, flank = map(color, ("302E30", "50454B", "685458"))
        throat, rust, seam = map(color, ("AF8777", "965E4D", "503E42"))
        snout, brow, lip = map(color, ("816965", "695256", "362B2D"))
        orbital, iris_dark, iris_light, pupil = map(color, ("251C21", "8C4829", "D0A14B", "160F14"))
        if self.textured:
            dark, ridge, flank = map(color, ("40474A", "658279", "83A794"))
            throat, rust, seam = map(color, ("B59A74", "837165", "363B40"))
            snout, brow, lip = map(color, ("7C9C8F", "5E796F", "2D3636"))
            orbital, iris_dark, iris_light, pupil = map(color, ("201C1D", "AD633C", "EBC884", "100D0C"))
        head_z = self.bones["Head"][2]

        def anchored(bone, offset, width, upper, lower):
            return self.point(bone, *offset), width, upper, lower, {bone: 1}

        tail = []
        for index in range(10, 0, -1):
            bone = f"Tail{index:02d}"
            width = 46 * (1 - (index - 1) / 10.7) ** 1.18
            tail.append(anchored(bone, (0, 0, 0), width, width * .78, width * .69))
        main = [anchored("Tail10", (0, 0, -147), .28, .3, .24), *tail,
                ((0, 191, -85), 58, 43, 43, {"Tail01": .60, "Pelvis": .40}),
                ((0, 197, -39), 77, 54, 55, {"Pelvis": 1}),
                anchored("Pelvis", (0, -2, 0), 79, 58, 53),
                anchored("Spine", (0, -12, 16), 74, 56, 55),
                anchored("Spine1", (0, -6, 0), 76, 61, 62),
                anchored("Spine2", (0, 6, -13), 75, 68, 77),
                ((0, 174, 170), 66, 61, 74, {"Spine2": .8, "Neck": .2}),
                ((0, 179, 204), 51, 46, 52, {"Spine2": .25, "Neck": .75}),
                anchored("Neck1", (0, -1, -7), 37, 34, 42),
                anchored("Neck2", (0, 1, -4), 31, 30, 35),
                anchored("Neck3", (0, -1, -2), 25, 24, 32),
                anchored("Neck4", (0, -2, -2), 23, 22, 27),
                ((0, 390, head_z - 25), 25, 24, 24, {"Neck4": .60, "Head": .40}),
                anchored("Head", (0, 5, -8), 34, 34, 29),
                anchored("Head", (0, 7, 12), 42, 38, 31),
                anchored("Head", (0, 6, 33), 43, 35, 27),
                anchored("Head", (0, 3, 52), 35, 31, 21),
                anchored("Head", (0, 0, 71), 29, 23, 18),
                anchored("Head", (0, -4, 94), 23, 17, 13),
                anchored("Head", (0, -4, 111), 20, 15, 11.5),
                anchored("Head", (0, -5, 124), 14.5, 12, 10.5),
                anchored("Head", (0, -6, 131), 6.5, 7, 7),
                anchored("Head", (0, -7, 133), .55, .64, .65)]

        def dorsal_detail(center, theta, distance, width, upper, lower):
            z = center[2]
            side, y = abs(cos(theta)), sin(theta)
            neck = window(z, 179, 228, head_z - 28, head_z + 4)
            torso = window(z, -122, -50, 145, 215)
            head = smooth(head_z - 23, head_z + 4, z)
            # Increase scale density toward the snout without re-indexing the existing rows.
            snout_distance = max(0., z - head_z + 18)
            row_position = distance / 9.7 + (snout_distance - 15 * (1 - exp(-snout_distance / 15))) / 15.8
            relief, scale_tone = scales(row_position, theta / (2 * pi), 36)
            scale_size = smooth(.5, 13, width) * (1 - .43 * head)
            relief *= scale_size
            scale_tone *= .45 + .55 * scale_size
            # The costal arch and shoulder muscle sit across the sides of the chest.
            shoulder = bump(z, 139 - 26 * y, 43) * bump(y, .02, .52) * torso
            haunch = bump(z, -9 - 16 * y, 34) * bump(y, .04, .58) * torso
            ribs = cos((z + 29 * y + 11 * y * y) * .178) * 1.85
            ribs *= bump(z, 65, 57) * bump(y, -.34, .44) * torso
            tendon = bump(y, -.31 + .17 * sin(distance * .032), .17) * neck
            crest = bump(y, 1, .026) * (1 - head)
            dorsal = (5.5 + 5.2 * sin(distance * .052) ** 6) * crest * smooth(1, 15, width)
            osteoderm = bump(y, .72, .085) * (max(0., cos(distance * .17 + 5 * y)) ** 3)
            radial = (8.7 * shoulder + 5.5 * haunch + ribs + 3.9 * tendon + dorsal
                      + 4.3 * osteoderm * torso + 1.35 * relief)
            ventral = smooth(.25, .90, -y)
            paint = mix(mix(flank, ridge, smooth(.22, 1, y)), throat, ventral * (.50 + .43 * neck))
            paint = mix(paint, rust, bump(y, .52, .22) * (.30 + .14 * neck))
            paint = mix(paint, dark, .25 * (1 + sin(.080 * z + 1.5 * y)) * (1 - head) * (1 - ventral))
            paint = mix(paint, seam, osteoderm * .25 * torso)
            # Overlapping transverse scutes follow the curve of the throat.
            scute = neck * smooth(.36, .78, -y)
            fold = ((distance - 10 * side ** 1.5) % 10.8) / 10.8
            groove = bump(fold, .12, .105) * scute
            radial += scute * (2.15 * smooth(.20, .94, fold) - 1.0 * groove)
            paint = mix(paint, seam, .42 * groove)
            if z > head_z - 23:
                h = z - head_z
                orbit_y = .28 + .006 * (h - 37)
                eye_x = (h - 37) / 12.8
                eye_y = (y - orbit_y) / .155
                socket = bump(h, 36, 18) * bump(y, .29, .27)
                supraorbital = bump(h, 34, 23) * bump(y, .57 - .006 * (h - 34), .13)
                cheekbone = bump(h, 17, 23) * bump(y, -.31 + .011 * (h - 17), .19)
                nasal_bridge = bump(h, 79, 39) * bump(y, .91, .13)
                n_x = (h - 109) / 8.2
                n_y = (y - .38 - .025 * (h - 109)) / .21
                nostril = sqrt(n_x * n_x + n_y * n_y)
                radial += (5.8 * supraorbital + 4.3 * cheekbone + 3.1 * nasal_bridge
                           - 5.0 * socket + 2.1 * bump(nostril, .95, .27))
                paint = mix(paint, mix(brow, snout, smooth(31, 102, h)), head * .85)
                paint = mix(paint, seam, .68 * socket + .23 * cheekbone)
                paint = mix(paint, orbital, 1 - smooth(.64, .94, nostril))
                paint = mix(paint, lip, window(h, 12, 43, 127, 136) * smooth(.33, .84, -y))
                # Long almond-shaped eyelids border the recessed lens. The pupil
                # and iris share the curvature of the eye and have no emissive glow.
                aperture = abs(eye_y) + .80 * abs(eye_x) ** 1.65
                eye = 1 - smooth(.83, 1.12, aperture)
                lid = bump(aperture, 1.13, .24)
                radial += 1.12 * lid + 2.7 * eye * max(0., 1 - .41 * aperture) - 1.13 * relief * eye
                paint = mix(paint, dark, .66 * lid)
                iris_r = sqrt((eye_x * 1.9 - .13) ** 2 + (eye_y * .91) ** 2)
                rays = sin(atan2(eye_y, eye_x * 1.9 - .13) * 29 + iris_r * 4)
                iris = mix(iris_dark, iris_light, (.76 - .34 * min(1., iris_r)) + .065 * rays)
                lens = mix(iris, orbital, smooth(.77, 1.02, iris_r))
                slit = (abs(eye_x - .067) / .112) ** 1.55 + (eye_y / .86) ** 2
                lens = mix(lens, pupil, 1 - smooth(.50, 1.16, slit))
                reflection = bump(eye_x, .27, .095) * bump(eye_y, .40, .17)
                lens = mix(lens, color("DAC3AC"), .82 * reflection)
                paint = mix(paint, lens, eye)
                scale_tone *= 1 - .86 * eye
            return radial, y * radial, mul(paint, 1 + scale_tone)

        def spine_spacing(before, after):
            z = (before[2] + after[2]) * .5
            if z > head_z - 30:
                return .86
            if z < -155:
                return 4.0
            return 2.1

        self.sculpt("SculptedSkin", main, dorsal_detail, 180, spine_spacing, .89)

        def jaw_detail(center, theta, distance, width, upper, lower):
            y = sin(theta)
            z = center[2] - head_z
            relief, tone = scales(distance / 6.4, theta / (2 * pi), 24)
            chin = bump(z, 17, 24) * bump(y, -.25, .42)
            ridge = window(z, 18, 36, 117, 131) * bump(y, .23, .16)
            radial = relief * .95 + 4.8 * chin + 1.8 * ridge
            paint = mix(flank, throat, smooth(.03, 1, -y) * .70)
            paint = mix(paint, lip, smooth(.18, .87, y))
            return radial, y * radial, mul(paint, 1 + tone)

        jaw = [anchored("Jaw", (0, 5, -32), 17, 11, 11),
               anchored("Jaw", (0, 3, -16), 31, 13, 17),
               anchored("Jaw", (0, 2, 1), 34, 11, 17),
               anchored("Jaw", (0, 5, 24), 29, 8, 14),
               anchored("Jaw", (0, 7, 44), 25, 6.5, 13),
               anchored("Jaw", (0, 8, 65), 21, 6, 10),
               anchored("Jaw", (0, 9, 84), 17, 4.6, 7.5),
               anchored("Jaw", (0, 9.5, 99), 11, 3, 4.5),
               anchored("Jaw", (0, 10, 105), 2, 1, 1.5)]
        self.sculpt("SculptedSkin", jaw, jaw_detail, 120, 1.18, .78)

        def mouth_detail(center, theta, distance, width, upper, lower):
            y = sin(theta)
            return 0., 0., mix(color("36222C"), color("71434A"), .5 + .43 * y)

        # Position the tongue along the mouth floor above the sculpted jaw.
        tongue = [anchored("Tongue", (0, 6, -3), 11, 3.1, 2.7),
                  anchored("Tongue02", (0, 14, 0), 10, 3.2, 2.1),
                  anchored("Tongue03", (0, 22, 0), 7, 2.6, 1.7),
                  anchored("Tongue03", (0, 23, 20), 3, 1.3, 1),
                  anchored("Tongue03", (0, 24, 27), .35, .30, .25)]
        self.sculpt("OralTissue", tongue, mouth_detail, 32, 1.3)

        def keratin(bone, controls, root, tip, material="Keratin", grooves=.064, spacing=1.55, joints=None):
            sections = [anchored(bone, offset, width, width * depth, width * depth)
                        for offset, width, depth in controls]
            if joints:
                sections = [(*section[:4], {joint: 1}) for section, joint in zip(sections, joints)]
            def horn_detail(center, theta, distance, width, upper, lower):
                rings = .60 * sin(.56 * distance + .58 * cos(3 * theta)) + .40 * sin(1.63 * distance)
                flutes = cos(13 * theta + .017 * distance) + .45 * cos(7 * theta - .025 * distance)
                relief = width * grooves * (.70 * flutes + .37 * rings)
                shade = .29 + .62 * (1 - width / controls[0][1]) + .038 * rings
                paint = mul(mix(root, tip, max(0., min(1., shade))), 1 + .10 * flutes)
                return relief, sin(theta) * relief, paint
            self.sculpt(material, sections, horn_detail, 32, spacing, .87)

        for sign in (-1, 1):
            # Horns emerge low behind the eye and sweep backwards before curling up.
            side = "L" if sign > 0 else "R"
            horn_base, horn_tip = (color("776C64"), color("BFAF96")) if self.textured else (dark, color("B29381"))
            keratin("Head", [((sign * x, y, z), width, depth) for x, y, z, width, depth in HORN_PROFILE],
                    horn_base, horn_tip, joints=[f"Horn{side}{i}" for i in range(len(HORN_PROFILE))])
            for z, y, width, length in ((2, 4, 10, 30), (-9, -4, 8, 22), (-19, -9, 6, 14)):
                keratin("Head", [((sign * (33 - abs(z) * .38), y, z), width, .66),
                                 ((sign * (42 - abs(z) * .38), y + 3, z - length * .44), width * .60, .58),
                                 ((sign * (47 - abs(z) * .38), y + 7, z - length), .3, .46)],
                        dark, color("A27B65"))
            # Teeth sit inside the lip seam so the closed jaws cover the roots.
            for z, x, y, length, width in ((42, 27, -13, 10, 3.9), (54, 25, -12, 14, 4.1),
                                           (67, 23, -11, 11, 3.4), (79, 20, -11, 9, 3.0),
                                           (91, 17, -10, 7.6, 2.5), (103, 14, -9, 6.5, 2.1),
                                           (114, 10, -8, 5.2, 1.8), (122, 6, -8, 5.0, 1.6)):
                tooth_root, tip = color("8F7060"), color("E2CAB0")
                keratin("Head", [((sign * x, y, z), width, .75),
                                 ((sign * (x - 1.3), y - length * .60, z - .6), width * .69, .72),
                                 ((sign * (x - 2.2), y - length, z - 3), .17, .64)],
                        tooth_root, tip, "Enamel", grooves=.026, spacing=1.1)
                jaw_z = self.bones["Jaw"][2] - head_z
                keratin("Jaw", [((sign * (x - 3), 10, z - jaw_z + 3), width * .69, .74),
                                ((sign * (x - 4), 13, z - jaw_z + 2.4), width * .39, .69),
                                ((sign * (x - 4.4), 10 + length * .60, z - jaw_z + 1), .16, .60)],
                        tooth_root, tip, "Enamel", grooves=.026, spacing=1.1)

        # Low swept spines attach to the dorsal midline between the wing roots.
        for bone, x, y, z, width, height in (("Tail03", 0, 25, -15, 9, 9),
                                             ("Tail02", 0, 30, -14, 12, 13),
                                             ("Tail01", 0, 36, -15, 14, 15),
                                             ("Pelvis", 0, 50, -21, 15, 18),
                                             ("Spine", 0, 47, 5, 15, 20),
                                             ("Spine1", 0, 52, 0, 14, 18),
                                             ("Spine2", 0, 57, -18, 14, 17),
                                             ("Neck1", 0, 11, -24, 12, 21),
                                             ("Neck2", 0, 14, -25, 11, 22),
                                             ("Neck3", 0, 12, -20, 10, 18),
                                             ("Neck4", 0, 12, -18, 9, 16)):
            keratin(bone, [((x, y, z), width, .56), ((x, y + height * .8, z - 9), width * .64, .51),
                           ((x, y + height, z - 24), .28, .55)], dark, rust)

        def limb_detail(center, theta, distance, width, upper, lower):
            y = sin(theta)
            relief, tone = scales(distance / 8.8, theta / (2 * pi), 16)
            sinew = (bump(y, .24 + .10 * sin(distance * .06), .16)
                     * (bump(center[1], 127, 35) + .52 * bump(center[1], 49, 38)))
            radial = .99 * relief + 3.1 * sinew
            paint = mix(flank, dark, smooth(.05, .97, y) * .73)
            paint = mix(paint, throat, .36 * smooth(.50, 1, -y))
            return radial, y * radial, mul(paint, 1 + tone)

        for sign, side in ((1, "L-"), (-1, "R-")):
            thigh, calf, hock, foot = (side + name for name in ("Thigh", "Calf", "HorseLink", "Foot"))
            leg = [anchored(thigh, (-sign * 24, 25, -19), 16, 24, 23),
                   anchored(thigh, (sign * 1, -6, -7), 38, 49, 43),
                   anchored(thigh, (sign * 6, -37, 5), 42, 51, 39),
                   anchored(calf, (sign * 1, 25, 6), 28, 34, 23),
                   anchored(calf, (0, 1, 1), 24, 26, 21),
                   anchored(hock, (0, 7, 28), 20, 24, 17),
                   anchored(hock, (0, 0, 0), 16, 19, 14),
                   anchored(foot, (0, 11, -5), 15, 17, 16),
                   anchored(foot, (0, 0, 0), 19, 17, 16),
                   anchored(foot, (0, -23, 7), 22, 16, 11),
                   anchored(foot, (0, -26, 19), 17, 10, 7)]
            self.sculpt("SculptedSkin", leg, limb_detail, 64, 1.95, .91)
            for digit in range(3):
                toe = side + f"Toe{digit}"
                digits = [anchored(foot, (0, -20, 7), 9, 9, 7),
                          anchored(toe, (0, 2.6, -2), 9, 7, 6),
                          anchored(toe + "1", (0, 2.2, 0), 7, 6, 4.5),
                          anchored(toe + "2", (0, 1.7, 0), 5.5, 4.7, 4),
                          anchored(toe + "2", (0, 1.8, 5), 4, 3.5, 3)]
                self.sculpt("SculptedSkin", digits, limb_detail, 32, 1.4, .86)
                spread = sign * (1 - digit) * 3.1
                keratin(toe + "2", [((0, 2, .7), 5.7, .79), ((spread * .6, 3.8, 8.8), 4.3, .73),
                                    ((spread, 2.3, 16), 2.5, .71), ((spread, -.6, 20), .2, .62)],
                        dark, color("BB9D8C"))

    def membrane(self, ray_a, ray_b, sign, panel):
        mesh = self.surfaces["Membrane"]
        start = len(mesh.positions)
        rows, columns = 20, 18
        black = color("37242C")
        copper = color("B75A3B")
        amber = color("DA8850")
        rim = color("68302D")
        if self.textured:
            black, copper, amber, rim = map(color, ("513E36", "9D7764", "C9A484", "594538"))
        # Each ray is sampled at the finger joints on both sides of the
        # fabric. Adjacent panels share the same shape and weights at seams.
        def along(ray, t):
            segment = min(int(t * (len(ray) - 1)), len(ray) - 2)
            fraction = t * (len(ray) - 1) - segment
            a, b = ray[segment:segment + 2]
            return mix(a[0], b[0], fraction), blend_weights(a[1], b[1], fraction)

        for row in range(rows + 1):
            t = max(.008, row / rows)
            left, lw = along(ray_a, t)
            right, rw = along(ray_b, t)
            for column in range(columns + 1):
                u = column / columns
                point = mix(left, right, u)
                bend = sin(pi * u)
                scallop = .23 * bend * t ** 5
                point = mix(point, ray_a[0][0], scallop)
                point = add(point, (0, 27 * bend * sin(pi * t) - 6 * bend * t, 0))
                paint = mix(black, copper, min(1, t * 2) * (.53 + .47 * bend))
                veins = sin(u * 34 + t * 9 + panel * 1.8) * sin(u * 11 - t * 24)
                paint = mix(paint, amber, max(0, .47 - abs(t - .58) * 1.8) * bend)
                paint = mix(paint, rim, max(0, (t - .83) / .17) * .83)
                paint = mul(paint, .92 + veins * .17 + self.random.uniform(-.08, .08))
                if self.textured:
                    # Folds and veins peel away from either spar and become
                    # finer toward the broad unreinforced part of each panel.
                    strand = u + 0.043 * sin(9 * t + u * 4) + 0.028 * sin(19 * t - panel)
                    trough = 1 - smooth(.017, .067, abs(sin((strand * (8.4 + panel) + t * 0.71) * pi)))
                    branches = 1 - smooth(.025, .16, abs(sin((strand * 15 - t * 2.1 + panel * 0.71) * pi)))
                    fade = sin(pi * u) ** .68 * smooth(.09, .26, t)
                    paint = mix(paint, mix(rim, black, .42), fade * (trough * .45 + branches * .14))
                mesh.vertex(point, paint, blend_weights(lw, rw, u), (panel + u, t * 2.4, 0))
        stride = columns + 1
        for row in range(rows):
            for column in range(columns):
                a = start + row * stride + column
                if sign > 0:
                    mesh.quad(a, a + stride, a + stride + 1, a + 1)
                else:
                    mesh.quad(a, a + 1, a + stride + 1, a + stride)

    def wings(self):
        coal, slate = color("1C262D"), color("607479")
        bronze = color("8B6553")
        if self.textured:
            coal, slate, bronze = map(color, ("314341", "68857C", "857260"))
        for sign in (-1, 1):
            side = "L-" if sign > 0 else "R-"
            arm = [side + suffix for suffix in ("Clavicle", "UpperArm", "Forearm", "Hand")]
            self.strand(arm, [(25, 35), (36, 39), (26, 25), (16, 17)], slate, coal, sides=16)
            self.horn(arm[1], [((0, 19, 0), 26, .9), ((sign * 45, 33, -6), 20, .72),
                               ((sign * 71, 34, -29), 7, .8), ((sign * 86, 45, -54), .7, .6)],
                      slate, bronze, "Armor")
            self.horn(arm[2], [((0, 13, 1), 16, .8), ((sign * 28, 26, -17), 11, .8),
                               ((sign * 46, 39, -43), .6, .7)], coal, bronze, "Armor")
            wrist = self.point(arm[-1])
            rays = []
            for finger, reach in ((2, 145), (3, 128), (4, 99)):
                base = side + "Finger" + str(finger)
                middle, last = base + "1", base + "2"
                tip = add(self.point(last), mul(unit(sub(self.point(last), self.point(middle))), reach))
                rays.append([(wrist, {arm[-1]: 1}), (self.point(base), {base: 1}),
                             (self.point(middle), {middle: 1}), (self.point(last), {last: 1}),
                             (tip, {last: 1})])
                self.tube("Hide", [
                    (wrist, 14, 14, {arm[-1]: 1}),
                    (self.point(base), 15, 14, {base: 1}),
                    (self.point(middle), 9, 9, {middle: 1}),
                    (self.point(last), 6, 6, {last: 1}),
                    (tip, 1.0, 1.0, {last: 1}),
                ], slate, coal, 11)
            # Rear continuation attaches to the same elbow and chest bones that
            # fold the original patagium during landing and walking.
            elbow = [side + suffix for suffix in ("Elbow", "Elbow02", "Elbow03")]
            rays.append([(wrist, {arm[-1]: 1}), (self.point(elbow[0]), {elbow[0]: 1}),
                         (self.point(elbow[1]), {elbow[1]: 1}), (self.point(elbow[2]), {elbow[2]: 1}),
                         (self.point(elbow[2], -sign * 13, 0, -34), {elbow[2]: 1})])
            rays.append([(wrist, {arm[-1]: 1}), (self.point(arm[1]), {arm[1]: 1}),
                         ((sign * 59, 177, 81), {"Spine1": 1}),
                         ((sign * 65, 176, -1), {"Pelvis": .55, "Spine1": .45}),
                         ((sign * 46, 179, -88), {"Tail01": .7, "Pelvis": .3})])
            for panel, (a, b) in enumerate(zip(rays, rays[1:])):
                self.membrane(a, b, sign, panel)
            claw = side + "Finger02"
            self.strand([arm[-1], side + "Finger0", side + "Finger01", claw],
                        [(12, 13), (13, 11), (10, 9), (8, 7)], slate, coal)
            self.horn(claw, [((0, 0, -5), 10, .7), ((sign * 7, 7, 13), 8, .7),
                              ((sign * 13, -1, 30), 5, .7), ((sign * 11, -23, 41), .6, .6)],
                      bronze, color("D9AA82"))


def read_source():
    with SOURCE.open("rb") as file:
        magic, version, _ = struct.unpack("<4sII", file.read(12))
        assert (magic, version) == (b"glTF", 2)
        size, _ = struct.unpack("<I4s", file.read(8))
        document = json.loads(file.read(size))
        size, _ = struct.unpack("<I4s", file.read(8))
        return document, file.read(size)


def proportions(name):
    if name in {"Neck1", "Neck2", "Neck3", "Neck4", "Head", "NeckFat"}:
        return 1.63
    if name[2:].startswith(("Forearm", "Hand", "Finger", "Elbow0")):
        return 1.25
    if name.startswith("Tail") and name != "Tail01":
        return 1.13
    if name.endswith("-Thigh"):
        return 1.23
    return 1.0


def reshape_rig(document, payload):
    nodes = document["nodes"]
    skin = document["skins"][0]
    joints = skin["joints"]
    accessor = document["accessors"][skin["inverseBindMatrices"]]
    view = document["bufferViews"][accessor["bufferView"]]
    start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    binds = {joint: list(struct.unpack_from("<16f", payload, start + i * 64))
             for i, joint in enumerate(joints)}
    old = {i: tuple(-dot(m[12:15], m[axis*4:axis*4+3]) for axis in range(3))
           for i, m in binds.items()}
    positions = {}
    factors = {}
    parents = {child: index for index, node in enumerate(nodes) for child in node.get("children", [])}
    for joint in joints:
        node = nodes[joint]
        name = node["name"]
        factor = proportions(name)
        parent = parents[joint]
        parent_old = old.get(parent, (0, 0, 0))
        positions[joint] = add(positions.get(parent, (0, 0, 0)), mul(sub(old[joint], parent_old), factor))
        if factor != 1:
            node["translation"] = mul(node["translation"], factor)
            factors[joint] = factor
        matrix = binds[joint]
        matrix[12:15] = [-dot(positions[joint], matrix[axis:12:4]) for axis in range(3)]
    return positions, factors, [value for joint in joints for value in binds[joint]]


class GltfBuffer:
    def __init__(self, original, payload):
        self.original = original
        self.payload = payload
        self.data = bytearray()
        self.views = []
        self.accessors = []
        self.copied = {}
        self.scaled = {}

    def view(self, data, **properties):
        self.data.extend(bytes(-len(self.data) % 4))
        index = len(self.views)
        self.views.append(dict(properties, buffer=0, byteOffset=len(self.data), byteLength=len(data)))
        self.data.extend(data)
        return index

    def accessor(self, data, component, size, kind, **properties):
        index = len(self.accessors)
        count = len(data) // size
        self.accessors.append(dict(properties, bufferView=self.view(data.tobytes()),
                                   componentType=component, count=count, type=kind))
        return index

    def source_bytes(self, view_index):
        view = self.original["bufferViews"][view_index]
        start = view.get("byteOffset", 0)
        return memoryview(self.payload)[start:start + view["byteLength"]]

    def animation_accessor(self, index, factor=1):
        key = (index, factor)
        if key in self.scaled:
            return self.scaled[key]
        accessor = self.original["accessors"][index].copy()
        old_view = accessor["bufferView"]
        if factor != 1:
            start = accessor.get("byteOffset", 0)
            count = accessor["count"] * 3
            values = self.source_bytes(old_view)[start:start + count * 4].cast("f")
            result = self.accessor(array("f", (x * factor for x in values)), 5126, 3, "VEC3")
        else:
            if old_view not in self.copied:
                self.copied[old_view] = self.view(self.source_bytes(old_view))
            result = len(self.accessors)
            self.accessors.append(dict(accessor, bufferView=self.copied[old_view]))
        self.scaled[key] = result
        return result


def face_weights(weights, point, head):
    _, y, z = sub(point, head)
    result = weights.copy()
    for parent, back, front, split in (("Head", "FaceCrown", "FaceBridge", (36, 83)),
                                        ("Jaw", "FaceCheek", "FaceChin", (49, 92))):
        if parent not in result:
            continue
        weight = result.pop(parent)
        front_mix = smooth(*split, z)
        # Keep the lips and tip attached to the animated jaw/skull. Only
        # the surrounding skin follows the scale pivots.
        lip_clearance = smooth(-15., 0., y) if parent == "Head" else 1 - smooth(-30., -20., y)
        amount = smooth(-26, 6, z) * (1 - smooth(115, 126, z)) * lip_clearance
        result[parent] = weight * (1 - amount)
        result[back] = weight * amount * (1 - front_mix)
        result[front] = weight * amount * front_mix
    return result


def rotation_quaternion(matrix):
    """Convert a column-major orthogonal glTF matrix to an XYZW quaternion."""
    diagonal = [matrix[0], matrix[5], matrix[10]]
    trace = sum(diagonal)
    if trace > 0:
        s = 2 * sqrt(trace + 1)
        return [(matrix[6] - matrix[9]) / s, (matrix[8] - matrix[2]) / s,
                (matrix[1] - matrix[4]) / s, s / 4]
    i = diagonal.index(max(diagonal))
    j, k = (i + 1) % 3, (i + 2) % 3
    s = 2 * sqrt(1 + diagonal[i] - diagonal[j] - diagonal[k])
    q = [0., 0., 0., (matrix[4*j+k] - matrix[4*k+j]) / s]
    q[i] = s / 4
    q[j] = (matrix[4*j+i] + matrix[4*i+j]) / s
    q[k] = (matrix[4*k+i] + matrix[4*i+k]) / s
    return q


def add_edit_joints(nodes, skin, names, binds, positions):
    joint_indices = {name: index for index, name in names.items()}
    head = joint_indices["Head"]
    def append_joint(name, parent, model_offset, align_to_model=False):
        index = len(nodes)
        slot = skin["joints"].index(parent)
        matrix = binds[slot * 16:slot * 16 + 16]
        offset = [dot(model_offset, matrix[axis:12:4]) for axis in range(3)]
        node = {"name": name, "translation": offset}
        if align_to_model:
            # The local rotation cancels the parent's rest rotation. The
            # three scale axes now match model width, height and length.
            node["rotation"] = rotation_quaternion(matrix)
            center = add(positions[parent], model_offset)
            matrix = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, *mul(center, -1), 1]
        else:
            matrix[12:15] = sub(matrix[12:15], offset)
        nodes.append(node)
        nodes[parent].setdefault("children", []).append(index)
        names[index] = name
        skin["joints"].append(index)
        binds.extend(matrix)

    for name, (parent_name, center) in FACE_JOINTS.items():
        parent = joint_indices[parent_name]
        offset = sub(add(positions[head], center), positions[parent])
        append_joint(name, parent, offset, align_to_model=True)
    for side, sign in (("L", 1), ("R", -1)):
        for i, (x, y, z, _, _) in enumerate(HORN_PROFILE):
            append_joint(f"Horn{side}{i}", head, (sign * x, y, z))


def uv_seams(surface):
    """Split only seam corners so imported tangents do not cross a full tile."""
    samples = [(i, (u, v)) for i, (u, v, _) in enumerate(surface.uvs)]
    alternatives = {}
    indices = array("I")
    for triangle in surface.triangles:
        uv = [surface.uvs[index] for index in triangle]
        period = max(point[2] for point in uv)
        wraps = period and max(point[0] for point in uv) - min(point[0] for point in uv) > period * .5
        for index, (u, v, _) in zip(triangle, uv):
            if wraps and u < period * .5:
                if index not in alternatives:
                    alternatives[index] = len(samples)
                    samples.append((index, (u + period, v)))
                index = alternatives[index]
            indices.append(index)
    return samples, indices


def pack_surface(buffer, surface, joint_ids, material, face_center, textured=False):
    normals = [(0, 0, 0) for _ in surface.positions]
    indices = array("I")
    for a, b, c in surface.triangles:
        normal = cross(sub(surface.positions[b], surface.positions[a]), sub(surface.positions[c], surface.positions[a]))
        for index in (a, b, c):
            normals[index] = add(normals[index], normal)
        indices.extend((a, b, c))
    samples = None
    if textured:
        samples, indices = uv_seams(surface)
    source_indices = [index for index, _ in samples] if samples else range(len(surface.positions))
    joint_data, weight_data = array("H"), array("f")
    for index in source_indices:
        weights, point = surface.weights[index], surface.positions[index]
        if face_center is not None:
            weights = face_weights(weights, point, face_center)
        chosen = sorted(weights.items(), key=lambda item: -item[1])[:4]
        total = sum(weight for _, weight in chosen)
        joint_data.extend([joint_ids[name] for name, _ in chosen] + [0] * (4 - len(chosen)))
        weight_data.extend([weight / total for _, weight in chosen] + [0] * (4 - len(chosen)))

    def floats(vectors):
        return array("f", (value for vector in vectors for value in vector))

    positions = list(zip(*surface.positions))
    primitive = {
        "attributes": {
            "POSITION": buffer.accessor(floats(surface.positions[i] for i in source_indices), 5126, 3, "VEC3",
                                        min=[min(axis) for axis in positions], max=[max(axis) for axis in positions]),
            "NORMAL": buffer.accessor(floats(unit(normals[i]) for i in source_indices), 5126, 3, "VEC3"),
            "COLOR_0": buffer.accessor(floats(surface.colors[i] for i in source_indices), 5126, 3, "VEC3"),
            "JOINTS_0": buffer.accessor(joint_data, 5123, 4, "VEC4"),
            "WEIGHTS_0": buffer.accessor(weight_data, 5126, 4, "VEC4"),
        },
        "indices": buffer.accessor(indices, 5125, 1, "SCALAR"),
        "material": material,
    }
    if samples:
        primitive["attributes"]["TEXCOORD_0"] = buffer.accessor(floats(uv for _, uv in samples), 5126, 2, "VEC2")
    return primitive


def add_textures(buffer):
    from flintscale_textures import bake_tiles

    assets, images, textures = {}, [], []
    for tile, data in bake_tiles().items():
        indices = []
        for suffix, png in zip(("albedo", "normal", "roughness_ao"), data):
            indices.append(len(textures))
            textures.append({"source": len(images), "sampler": 0})
            images.append({"name": f"Flintscale_{tile}_{suffix}", "bufferView": buffer.view(png),
                           "mimeType": "image/png"})
        assets[tile] = indices
    return assets, images, textures


def build(textured=False):
    destination = FLINTSCALE_TARGET if textured else TARGET
    model_name = "Flintscale" if textured else "Embercrown"
    original, payload = read_source()
    positions, factors, binds = reshape_rig(original, payload)
    nodes, skins = original["nodes"], original["skins"]
    names = {joint: nodes[joint]["name"] for joint in positions}
    dragon = DragonMesh({names[joint]: point for joint, point in positions.items()}, textured)
    # Keep the wing variation on the same random sequence as the original build.
    for _ in range(2894):
        dragon.random.random()
    dragon.wings()
    dragon.anatomy()
    buffer = GltfBuffer(original, payload)
    add_edit_joints(nodes, skins[0], names, binds, positions)
    skins[0]["inverseBindMatrices"] = buffer.accessor(array("f", binds), 5126, 16, "MAT4")
    skins[0]["name"] = f"{model_name}Rig"
    for node in nodes:
        if "mesh" in node:
            node["name"] = f"{model_name}_Anatomy"
    joint_ids = {names[joint]: index for index, joint in enumerate(skins[0]["joints"])}
    materials, primitives = [], []
    roughness = {"Membrane": .83, "SculptedSkin": .73, "Keratin": .62, "OralTissue": .46, "Enamel": .54}
    textures_by_surface = {"SculptedSkin": "scales", "Hide": "scales", "Membrane": "membrane",
                           "Armor": "horn", "Ivory": "horn", "Keratin": "horn", "Enamel": "horn"}
    if textured:
        assets, images, textures = add_textures(buffer)
    for name, surface in dragon.surfaces.items():
        material = {"name": name, "doubleSided": name in ("Armor", "Membrane"),
                    "pbrMetallicRoughness": {"metallicFactor": .12 if name == "Armor" else 0,
                                             "roughnessFactor": roughness.get(name, .67)}}
        face_center = dragon.bones["Head"] if name == "SculptedSkin" else None
        tile = textures_by_surface.get(name) if textured else None
        if tile:
            albedo, normal, surface_map = assets[tile]
            pbr = material["pbrMetallicRoughness"]
            pbr.update(baseColorTexture={"index": albedo}, metallicRoughnessTexture={"index": surface_map},
                       metallicFactor=0, roughnessFactor=1)
            material.update(normalTexture={"index": normal, "scale": .78 if name == "Enamel" else 1.05},
                            occlusionTexture={"index": surface_map, "strength": .58})
        primitives.append(pack_surface(buffer, surface, joint_ids, len(materials), face_center, tile is not None))
        materials.append(material)

    animations = []
    for animation in original["animations"]:
        channels, samplers = [], []
        for channel in animation["channels"]:
            target = channel["target"]
            sampler = animation["samplers"][channel["sampler"]].copy()
            factor = factors.get(target["node"], 1) if target["path"] == "translation" else 1
            sampler["input"] = buffer.animation_accessor(sampler["input"])
            sampler["output"] = buffer.animation_accessor(sampler["output"], factor)
            channels.append({"sampler": len(samplers), "target": target})
            samplers.append(sampler)
        animations.append({"name": animation["name"], "channels": channels, "samplers": samplers})

    buffer.data.extend(bytes(-len(buffer.data) % 4))
    output = dict(asset={"version": "2.0", "generator": f"{model_name} dragon builder"}, scene=original["scene"],
                  scenes=original["scenes"], nodes=nodes, skins=skins, animations=animations,
                  meshes=[{"name": model_name, "primitives": primitives}], materials=materials,
                  buffers=[{"byteLength": len(buffer.data)}], bufferViews=buffer.views, accessors=buffer.accessors)
    if textured:
        output.update(images=images, textures=textures,
                      samplers=[{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}])
    description = json.dumps(output, separators=(",", ":")).encode()
    description += b" " * (-len(description) % 4)
    with destination.open("wb") as file:
        file.write(struct.pack("<4sII", b"glTF", 2, 28 + len(description) + len(buffer.data)))
        file.write(struct.pack("<I4s", len(description), b"JSON"))
        file.write(description)
        file.write(struct.pack("<I4s", len(buffer.data), b"BIN\0"))
        file.write(buffer.data)
    print(f"{destination}: {sum(len(s.positions) for s in dragon.surfaces.values()):,} source vertices,"
          f" {len(animations)} animations, {destination.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--flintscale", action="store_true", help="Build the separately textured dragon.")
    build(textured=parser.parse_args().flintscale)
