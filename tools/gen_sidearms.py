#!/usr/bin/env python3
"""보조무기(소음 권총, 대형 권총, 투척 단검)·근접무기(도끼, 나이프, 카타나)·투척 유틸리티(다이너마이트, 화염병) GLB를 프리미티브로 직접 모델링한다. (사진 기반이 아닌 절차적 모델)
사용: python tools/gen_sidearms.py [출력 폴더 [모델이름...]]
필요: numpy trimesh shapely mapbox-earcut
"""
import json, os, sys
import numpy as np, trimesh
from shapely.geometry import Polygon, Point

OUT = sys.argv[1] if len(sys.argv) > 1 else 'public/models'
ONLY = sys.argv[2:]  # 지정하면 그 모델만 다시 만든다 (예: python tools/gen_sidearms.py public/models taser revolver)


def prism(pts, width, holes=None, x=0.0):
	"""옆모습 (z, y) 폴리곤을 x축 방향으로 width만큼 압출."""
	m = trimesh.creation.extrude_polygon(Polygon(pts, holes or []), width)
	v = np.asarray(m.vertices)
	m.vertices = np.stack([v[:, 2] - width / 2 + x, v[:, 1], v[:, 0]], axis=1)
	m.fix_normals()
	return m


def ring(cz, cy, r_out, r_in, width, x=0.0):
	poly = Polygon(Point(cz, cy).buffer(r_out, 24).exterior.coords, [Point(cz, cy).buffer(r_in, 24).exterior.coords])
	m = trimesh.creation.extrude_polygon(poly, width)
	v = np.asarray(m.vertices)
	m.vertices = np.stack([v[:, 2] - width / 2 + x, v[:, 1], v[:, 0]], axis=1)
	m.fix_normals()
	return m


def cyl(radius, length, z0, y, x=0.0, sections=32):
	m = trimesh.creation.cylinder(radius=radius, height=length, sections=sections)  # 기본 축 = z
	m.apply_translation([x, y, z0 - length / 2])
	return m


def box(w, h, d, x, y, z):
	m = trimesh.creation.box((w, h, d)); m.apply_translation([x, y, z]); return m


def mat(name, color, metal, rough):
	return trimesh.visual.material.PBRMaterial(name=name, baseColorFactor=[*color, 1.0], metallicFactor=metal, roughnessFactor=rough)


STEEL, NICKEL, BLACK, GRIP = (0.20, 0.22, 0.26), (0.80, 0.74, 0.58), (0.035, 0.035, 0.04), (0.07, 0.045, 0.035)
GUNMETAL, CORD = (0.30, 0.31, 0.33), (0.05, 0.05, 0.055)


def suppressed_pistol():
	slide = prism([(-0.19, 0.020), (-0.19, 0.062), (-0.165, 0.071), (0.07, 0.071), (0.075, 0.064), (0.075, 0.024)], 0.034)
	slide_front = prism([(-0.19, 0.020), (-0.19, 0.062), (-0.165, 0.071), (-0.04, 0.071), (-0.04, 0.020)], 0.0345)
	frame = prism([(-0.17, 0.020), (0.07, 0.020), (0.075, 0.0), (0.09, -0.135), (0.045, -0.14), (0.028, -0.06), (0.012, -0.045),
		(-0.035, -0.045), (-0.04, 0.0), (-0.17, 0.0)], 0.030)
	guard = prism([(-0.042, -0.003), (0.014, -0.003), (0.014, -0.048), (-0.036, -0.048)], 0.012,
		holes=[[(-0.033, -0.012), (0.006, -0.012), (0.006, -0.040), (-0.028, -0.040)]])
	grip = [(0.074, 0.012), (0.082, 0.0), (0.088, -0.13), (0.052, -0.134), (0.034, -0.05)]
	parts = [
		(slide, mat('slide', STEEL, 0.9, 0.32)), (slide_front, mat('nickel', NICKEL, 0.95, 0.30)), (frame, mat('frame', STEEL, 0.9, 0.38)),
		(guard, mat('guard', STEEL, 0.9, 0.38)), (prism(grip, 0.004, x=-0.0175), mat('grip', GRIP, 0.0, 0.55)), (prism(grip, 0.004, x=0.0175), mat('grip', GRIP, 0.0, 0.55)),
		(prism([(-0.012, -0.004), (-0.004, -0.004), (0.002, -0.034), (-0.006, -0.034)], 0.006), mat('trigger', BLACK, 0.5, 0.5)),
		(box(0.012, 0.012, 0.014, 0, 0.077, 0.062), mat('sight', BLACK, 0.4, 0.6)), (box(0.008, 0.012, 0.012, 0, 0.077, -0.175), mat('sight', BLACK, 0.4, 0.6)),
		(box(0.022, 0.020, 0.06, 0, -0.012, -0.12), mat('mount', STEEL, 0.9, 0.4)), (cyl(0.0225, 0.20, -0.14, -0.012), mat('suppressor', BLACK, 0.55, 0.45)),
		(cyl(0.0235, 0.012, -0.335, -0.012), mat('cap', (0.1, 0.1, 0.12), 0.8, 0.3)), (cyl(0.011, 0.04, -0.19, 0.040), mat('barrel', STEEL, 0.9, 0.3)),
	]
	return parts, dict(length=0.42, muzzle=[0.0, -0.012, -0.341], top=0.077)


def heavy_pistol():
	slide = prism([(-0.20, 0.022), (-0.20, 0.076), (0.07, 0.076), (0.076, 0.066), (0.076, 0.026)], 0.036)
	frame = prism([(-0.20, 0.022), (0.07, 0.022), (0.076, 0.0), (0.095, -0.14), (0.05, -0.146), (0.03, -0.06), (0.012, -0.048),
		(-0.04, -0.048), (-0.046, 0.0), (-0.20, 0.0)], 0.032)
	guard = prism([(-0.046, -0.003), (0.016, -0.003), (0.016, -0.052), (-0.040, -0.052)], 0.012,
		holes=[[(-0.037, -0.012), (0.008, -0.012), (0.008, -0.044), (-0.031, -0.044)]])
	grip = [(0.078, 0.014), (0.088, 0.0), (0.094, -0.14), (0.052, -0.145), (0.036, -0.05)]
	parts = [
		(slide, mat('slide', GUNMETAL, 0.9, 0.35)), (frame, mat('frame', GUNMETAL, 0.9, 0.4)), (guard, mat('guard', GUNMETAL, 0.9, 0.4)),
		(prism(grip, 0.006, x=-0.019), mat('grip', BLACK, 0.0, 0.7)), (prism(grip, 0.006, x=0.019), mat('grip', BLACK, 0.0, 0.7)),
		(box(0.022, 0.008, 0.24, 0, 0.080, -0.065), mat('rail', GUNMETAL, 0.9, 0.35)),
		(prism([(-0.012, -0.004), (-0.004, -0.004), (0.002, -0.036), (-0.006, -0.036)], 0.006), mat('trigger', BLACK, 0.5, 0.5)),
		(box(0.010, 0.016, 0.012, 0, 0.092, 0.060), mat('sight', BLACK, 0.4, 0.6)), (box(0.008, 0.012, 0.010, 0, 0.088, -0.19), mat('sight', BLACK, 0.4, 0.6)),
		(prism([(0.07, 0.07), (0.092, 0.082), (0.082, 0.066)], 0.008), mat('hammer', STEEL, 0.9, 0.4)),
	]
	for i in range(3):  # 총구 제퇴기 슬롯
		parts.append((box(0.024, 0.006, 0.010, 0, 0.0765, -0.185 + i * 0.022), mat('vent', BLACK, 0.2, 0.8)))
		parts.append((box(0.038, 0.030, 0.010, 0, 0.055, -0.185 + i * 0.022), mat('vent', (0.02, 0.02, 0.025), 0.2, 0.8)))
	return parts, dict(length=0.30, muzzle=[0.0, 0.05, -0.20], top=0.092)


def throwing_knife():
	blade = prism([(-0.205, 0.0), (-0.190, 0.007), (-0.150, 0.012), (-0.025, 0.012), (-0.025, -0.016), (-0.095, -0.016), (-0.150, -0.009)], 0.0045)
	guard = prism([(-0.030, 0.016), (-0.020, 0.016), (-0.020, -0.020), (-0.030, -0.020)], 0.008)
	handle = cyl(0.0095, 0.100, 0.030, -0.002)
	parts = [(blade, mat('blade', (0.045, 0.045, 0.05), 0.6, 0.42)), (guard, mat('guard', (0.05, 0.05, 0.055), 0.6, 0.45)),
		(handle, mat('cord', CORD, 0.0, 0.85)), (ring(0.098, -0.002, 0.020, 0.011, 0.008), mat('loop', CORD, 0.2, 0.7))]
	for i in range(11):  # 파라코드 감은 느낌의 링
		parts.append((cyl(0.0108, 0.0035, -0.016 + i * 0.0082, -0.002), mat('wrap', (0.09, 0.09, 0.1), 0.0, 0.8)))
	return parts, dict(length=0.31, muzzle=[0.0, 0.0, -0.205], top=0.016)


def c4():
	"""C4 폭약 팩: 올리브색 벽돌 + 테이프 + 기폭 장치(액정·붉은 LED·스위치) + 붉은 선."""
	OLIVE, TAPE, GREY = (0.17, 0.20, 0.13), (0.05, 0.05, 0.05), (0.12, 0.13, 0.12)
	parts = [(box(0.075, 0.034, 0.17, 0, 0, 0), mat('brick', OLIVE, 0.1, 0.8))]
	for dz in (-0.055, 0.055):
		parts.append((box(0.078, 0.036, 0.016, 0, 0, dz), mat('tape', TAPE, 0.0, 0.9)))
	parts.append((box(0.04, 0.008, 0.05, 0, 0.021, 0.0), mat('panel', GREY, 0.5, 0.5)))
	parts.append((box(0.028, 0.004, 0.026, 0, 0.026, 0.004), mat('lcd', (0.55, 0.72, 0.5), 0.0, 0.4)))
	led = trimesh.creation.cylinder(radius=0.006, height=0.006, sections=12); led.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0])); led.apply_translation([0.0, 0.026, -0.045])
	parts.append((led, mat('led', (0.9, 0.05, 0.05), 0.0, 0.3)))
	parts.append((box(0.012, 0.010, 0.014, 0.018, 0.026, -0.04), mat('switch', (0.85, 0.1, 0.08), 0.0, 0.5)))
	for i, dx in enumerate((-0.012, 0.012)):  # 붉은 기폭 선
		w = trimesh.creation.cylinder(radius=0.0018, height=0.10, sections=6); w.apply_translation([dx, 0.024, -0.13])
		parts.append((w, mat('wire', (0.85, 0.08, 0.08), 0.0, 0.6)))
	return parts, dict(length=0.17, muzzle=[0.0, 0.03, -0.08], top=0.04)


def snowball():
	"""눈덩이: 살짝 울퉁불퉁한 흰 구."""
	m = trimesh.creation.icosphere(subdivisions=2, radius=0.045)
	v = np.asarray(m.vertices); rng = np.random.default_rng(5)
	m.vertices = v * (1 + rng.uniform(-0.05, 0.05, (len(v), 1)))
	return [(m, mat('snow', (0.96, 0.98, 1.0), 0.0, 0.9))], dict(length=0.09, muzzle=[0.0, 0.0, 0.0], top=0.045)

def crossbow():
	"""석궁: 나무 개머리판·총열(레일) + 좌우로 뻗은 활(prod) + 시위 + 위에 얹은 조준경. 앞 = -z."""
	stock = prism([(0.42, 0.045), (0.30, 0.060), (0.10, 0.035), (-0.40, 0.030), (-0.40, 0.0), (0.0, -0.01), (0.08, -0.085), (0.15, -0.085), (0.18, -0.03), (0.30, -0.075), (0.42, -0.055)], 0.05)
	rail = box(0.022, 0.014, 0.80, 0.0, 0.042, -0.0)
	WOOD2, IRON = (0.42, 0.22, 0.09), (0.12, 0.12, 0.14)
	parts = [(stock, mat('wood', WOOD2, 0.0, 0.7)), (rail, mat('rail', IRON, 0.8, 0.4))]
	for sgn in (-1, 1):  # 활 양 날개: 앞쪽으로 살짝 휘어짐
		a = box(0.30, 0.016, 0.022, sgn * 0.17, 0.02, -0.34)
		b = box(0.26, 0.016, 0.022, sgn * 0.40, 0.02, -0.30); b.apply_transform(trimesh.transformations.rotation_matrix(sgn * 0.45, [0, 1, 0]))
		parts += [(a, mat('limb', (0.30, 0.15, 0.06), 0.1, 0.55)), (b, mat('limb', (0.30, 0.15, 0.06), 0.1, 0.55))]
	for sgn in (-1, 1):  # 시위: 날개 끝 → 가운데 걸쇠
		s = trimesh.creation.cylinder(radius=0.0018, height=0.36, sections=6)
		s.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 0, 1])); s.apply_transform(trimesh.transformations.rotation_matrix(sgn * 0.52, [0, 1, 0]))
		s.apply_translation([sgn * 0.30, 0.02, -0.15]); parts.append((s, mat('string', (0.85, 0.82, 0.72), 0.0, 0.9)))
	parts.append((cyl(0.017, 0.26, -0.06, 0.082, sections=16), mat('scope', IRON, 0.8, 0.35)))
	parts.append((cyl(0.021, 0.04, -0.17, 0.082, sections=16), mat('scope', IRON, 0.8, 0.35)))
	parts.append((box(0.012, 0.03, 0.02, 0, 0.056, -0.1), mat('mount', IRON, 0.8, 0.4)))
	parts.append((box(0.012, 0.012, 0.012, 0, 0.0, 0.06), mat('trigger', IRON, 0.8, 0.4)))
	return parts, dict(length=0.84, muzzle=[0.0, 0.04, -0.42], top=0.10)

def bow():
	"""국궁(각궁)풍 복합궁: 세로로 선 활. 그립은 검게, 양 끝은 갈색 뿔 느낌, 시위는 +z 쪽."""
	n, H = 24, 0.56
	front, back = [], []
	for k in range(n + 1):
		t = -1 + 2 * k / n; y = t * H
		z = 0.10 * t ** 4 * 1.0 - 0.015 * (1 - abs(t)) + 0.04 * np.sin(t * 2.4) * (1 - abs(t))  # 끝으로 갈수록 시위 쪽으로 휨, 중앙 S자
		w = 0.012 * (1.25 - 0.6 * abs(t))
		front.append((z - w, y)); back.append((z + w, y))
	limb = prism(front + back[::-1], 0.022)
	grip = prism([(-0.02, -0.07), (0.02, -0.07), (0.02, 0.07), (-0.02, 0.07)], 0.026)
	parts = [(limb, mat('horn', (0.42, 0.20, 0.08), 0.1, 0.55)), (grip, mat('grip', (0.04, 0.04, 0.045), 0.0, 0.85))]
	for y in (-0.16, 0.16, -0.36, 0.36):  # 금빛 감김
		b = trimesh.creation.cylinder(radius=0.017, height=0.016, sections=14)
		b.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0])); b.apply_translation([0, y, 0.0])
		parts.append((b, mat('gold', (0.85, 0.68, 0.25), 0.8, 0.35)))
	tipz = 0.10 - 0.0
	string = trimesh.creation.cylinder(radius=0.0016, height=2 * H, sections=6); string.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0])); string.apply_translation([0, 0, tipz])
	parts.append((string, mat('string', (0.85, 0.82, 0.72), 0.0, 0.9)))
	return parts, dict(length=2 * H, muzzle=[0.0, 0.0, -0.05], top=0.1)


def arrow():
	"""화살: 앞쪽(-z)이 촉, 뒤쪽에 깃."""
	parts = [(cyl(0.0035, 0.62, 0.30, 0.0, sections=8), mat('shaft', (0.55, 0.38, 0.2), 0.0, 0.8))]
	parts.append((prism([(-0.30, 0.012), (-0.37, 0.0), (-0.30, -0.012)], 0.004), mat('head', (0.6, 0.62, 0.65), 0.9, 0.3)))
	for dz in (0.25, 0.28):
		parts.append((box(0.05, 0.002, 0.04, 0, 0, dz), mat('fletch', (0.8, 0.15, 0.12), 0.0, 0.8)))
		parts.append((box(0.002, 0.05, 0.04, 0, 0, dz), mat('fletch', (0.8, 0.15, 0.12), 0.0, 0.8)))
	return parts, dict(length=0.68, muzzle=[0.0, 0.0, -0.38], top=0.02)


def spear():
	"""창: 긴 나무 자루 + 잎새형 철 촉 + 술/십자 날개 + 석끝(물미)."""
	L = 1.45
	shaft = cyl(0.0125, L, 0.55, 0.0, sections=14)
	blade = prism([(-0.85, 0.0), (-0.80, 0.030), (-0.72, 0.040), (-0.66, 0.022), (-0.60, 0.012), (-0.60, -0.012), (-0.66, -0.022), (-0.72, -0.040), (-0.80, -0.030)], 0.008)
	blade2 = prism([(-0.85, 0.0), (-0.80, 0.030), (-0.72, 0.040), (-0.66, 0.022), (-0.60, 0.012), (-0.60, -0.012), (-0.66, -0.022), (-0.72, -0.040), (-0.80, -0.030)], 0.008)
	blade2.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 0, 1]))
	guard = prism([(-0.595, 0.05), (-0.58, 0.0), (-0.595, -0.05), (-0.605, 0.0)], 0.012)
	socket = cyl(0.020, 0.07, -0.55, 0.0, sections=14)
	parts = [(shaft, mat('wood', (0.45, 0.25, 0.1), 0.0, 0.75)), (blade, mat('steel', (0.7, 0.72, 0.75), 1.0, 0.22)), (guard, mat('brass', (0.72, 0.58, 0.2), 0.9, 0.35)), (socket, mat('brass', (0.72, 0.58, 0.2), 0.9, 0.35))]
	parts.append((cyl(0.016, 0.04, 0.58, 0.0, sections=12), mat('cap', (0.78, 0.65, 0.22), 0.9, 0.35)))
	parts.append((cyl(0.0145, 0.28, 0.35, 0.0, sections=14), mat('bind', (0.28, 0.16, 0.07), 0.0, 0.85)))
	return parts, dict(length=1.46, muzzle=[0.0, 0.0, -0.85], top=0.05)


def timber_axe():
	"""장작 도끼: 검은 헤드(은빛 날) + 긴 검은 자루 + 붉은 그립. 날은 -z 쪽 위(+y)가 아니라 앞(-z)을 향한다."""
	head = prism([(-0.80, 0.0), (-0.84, 0.10), (-0.74, 0.115), (-0.62, 0.06), (-0.62, -0.05), (-0.74, -0.10), (-0.84, -0.09)], 0.026)
	edge = prism([(-0.80, 0.0), (-0.84, 0.10), (-0.88, 0.12), (-0.90, 0.0), (-0.88, -0.12), (-0.84, -0.09)], 0.008)
	shaft = cyl(0.0165, 1.30, 0.50, 0.0, sections=14)
	parts = [(head, mat('head', (0.05, 0.05, 0.055), 0.6, 0.45)), (edge, mat('edge', (0.78, 0.8, 0.82), 1.0, 0.2)), (shaft, mat('shaft', (0.05, 0.05, 0.055), 0.1, 0.7))]
	parts.append((cyl(0.0185, 0.34, 0.50, 0.0, sections=14), mat('grip', (0.85, 0.12, 0.08), 0.0, 0.7)))
	parts.append((prism([(0.50, 0.03), (0.52, 0.0), (0.50, -0.03), (0.47, -0.02), (0.47, 0.02)], 0.03), mat('grip', (0.85, 0.12, 0.08), 0.0, 0.7)))
	return parts, dict(length=1.42, muzzle=[0.0, 0.0, -0.9], top=0.12)


def axe():
	head = prism([(-0.14, 0.040), (-0.14, -0.020), (-0.205, -0.120), (-0.262, -0.095), (-0.225, 0.030), (-0.195, 0.085), (-0.150, 0.062)], 0.014)
	collar = prism([(-0.155, 0.045), (-0.100, 0.030), (-0.100, -0.030), (-0.155, -0.030)], 0.026)
	shaft = cyl(0.0135, 0.19, 0.05, 0.0)
	parts = [(head, mat('head', (0.06, 0.06, 0.07), 0.65, 0.38)), (collar, mat('collar', GUNMETAL, 0.9, 0.4)), (shaft, mat('shaft', GUNMETAL, 0.9, 0.45))]
	for i in range(9):  # 너얼 그립
		parts.append((cyl(0.0185 if i % 2 == 0 else 0.0165, 0.012, 0.045 + i * 0.0145, 0.0, sections=12), mat('grip', (0.03, 0.03, 0.035), 0.0, 0.85)))
	parts.append((cyl(0.019, 0.012, 0.188, 0.0), mat('cap', (0.85, 0.78, 0.1), 0.2, 0.5)))
	return parts, dict(length=0.46, muzzle=[0.0, -0.1, -0.24], top=0.085)


def talon_knife():
	blade = prism([(-0.40, 0.0), (-0.375, 0.026), (-0.30, 0.046), (-0.22, 0.052), (-0.14, 0.044), (-0.12, 0.0), (-0.20, -0.012), (-0.28, -0.014), (-0.345, -0.010)], 0.006)
	handle = cyl(0.0125, 0.19, -0.03, 0.0)
	guard = prism([(-0.12, 0.060), (-0.095, 0.0), (-0.12, -0.05), (-0.138, -0.01), (-0.135, 0.040)], 0.012)
	pommel = prism([(0.060, 0.012), (0.095, 0.0), (0.075, -0.03), (0.055, -0.012)], 0.010)
	BLADE, WRAP, GOLD = (0.06, 0.07, 0.11), (0.42, 0.40, 0.52), (0.85, 0.52, 0.14)
	parts = [(blade, mat('blade', BLADE, 0.55, 0.4)), (handle, mat('wrap', WRAP, 0.0, 0.8)), (guard, mat('guard', GOLD, 0.9, 0.3)), (pommel, mat('pommel', GOLD, 0.9, 0.3))]
	for i in range(8): parts.append((cyl(0.0132, 0.004, -0.10 + i * 0.020, 0.0, sections=16), mat('band', (0.13, 0.12, 0.17), 0.1, 0.7)))
	return parts, dict(length=0.50, muzzle=[0.0, 0.0, -0.40], top=0.06)


def katana():
	n, L, z0 = 28, 0.70, -0.115
	spine, edge = [], []
	for k in range(n + 1):
		t = k / n; c = 0.07 * t * t; w = 0.0155 * (1 - 0.45 * t)
		z = z0 - L * t
		spine.append((z, c + w)); edge.append((z, c - w))
	tip = (z0 - L - 0.012, 0.07 + 0.002)
	blade = prism(spine + [tip] + edge[::-1], 0.0055)
	guard_mesh = trimesh.creation.cylinder(radius=0.042, height=0.006, sections=6); guard_mesh.apply_translation([0, 0, -0.11])
	handle = cyl(0.0135, 0.29, 0.035, 0.0, sections=16)
	parts = [(blade, mat('blade', (0.86, 0.88, 0.9), 1.0, 0.18)), (guard_mesh, mat('tsuba', (0.14, 0.14, 0.16), 0.8, 0.35)), (handle, mat('handle', (0.03, 0.03, 0.035), 0.0, 0.8))]
	for i in range(14):  # 흰 감김
		parts.append((cyl(0.0143, 0.0045, -0.095 + i * 0.0195, 0.0, sections=16), mat('lace', (0.88, 0.88, 0.9), 0.0, 0.7)))
	parts.append((prism([(0.172, 0.014), (0.200, 0.0), (0.172, -0.014), (0.160, 0.0)], 0.012), mat('pommel', (0.7, 0.05, 0.08), 0.5, 0.4)))
	for dz, dy in [(-0.135, 0.015), (-0.145, -0.012)]:  # 붉은 보석 장식
		parts.append((box(0.012, 0.014, 0.012, 0, dy, dz), mat('gem', (0.8, 0.05, 0.08), 0.3, 0.3)))
	return parts, dict(length=0.99, muzzle=[0.0, 0.07, -0.82], top=0.085)



SILVER, WOOD, BLUED, TASER_BLACK, TASER_YELLOW = (0.62, 0.62, 0.64), (0.26, 0.12, 0.06), (0.04, 0.045, 0.06), (0.03, 0.03, 0.035), (0.95, 0.78, 0.05)


def sprayer():
	"""분사총(스프레이 건): 은색 몸통, 위쪽 캡, 앞쪽 노즐, 아래 에어 커넥터 2개."""
	body = prism([(-0.075, 0.045), (-0.075, 0.0), (0.045, 0.0), (0.060, 0.012), (0.060, 0.040), (0.030, 0.052), (-0.040, 0.052)], 0.034)
	grip = prism([(0.040, 0.004), (0.062, 0.004), (0.068, -0.14), (0.030, -0.145), (0.022, -0.06)], 0.030)
	trigger = prism([(-0.030, 0.0), (-0.012, 0.0), (-0.002, -0.050), (-0.016, -0.060), (-0.040, -0.030), (-0.044, -0.004)], 0.010)
	hook = prism([(0.030, 0.052), (0.048, 0.050), (0.040, 0.075), (0.026, 0.062)], 0.016)
	parts = [(body, mat('body', SILVER, 0.95, 0.35)), (grip, mat('grip', SILVER, 0.9, 0.45)), (trigger, mat('trigger', SILVER, 0.95, 0.3)), (hook, mat('hook', SILVER, 0.95, 0.3)),
		(cyl(0.020, 0.07, -0.075, 0.020), mat('nozzle', (0.75, 0.75, 0.78), 1.0, 0.25)), (cyl(0.012, 0.045, -0.145, 0.020), mat('tip', (0.35, 0.35, 0.38), 0.9, 0.3)),
		(cyl(0.020, 0.030, -0.150, 0.020, sections=6), mat('cap', (0.85, 0.85, 0.88), 1.0, 0.2)),
		(cyl(0.022, 0.050, 0.010, 0.075, sections=24), mat('top', (0.8, 0.8, 0.83), 1.0, 0.25)),
		(box(0.014, 0.034, 0.014, -0.030, 0.065, -0.040), mat('fitting', (0.85, 0.8, 0.5), 1.0, 0.3)),
		(box(0.014, 0.020, 0.014, 0.040, -0.150, 0.0), mat('air', (0.8, 0.8, 0.82), 1.0, 0.3)), (box(0.014, 0.020, 0.014, 0.062, -0.150, 0.0), mat('air', (0.8, 0.8, 0.82), 1.0, 0.3))]
	return parts, dict(length=0.26, muzzle=[0.0, 0.02, -0.19], top=0.08)


def revolver():
	"""리볼버(콜트 뉴 서비스 스타일): 청색 강철 + 체커링 나무 그립."""
	frame = prism([(-0.040, 0.050), (-0.040, 0.0), (-0.010, -0.010), (0.045, -0.012), (0.075, 0.020), (0.095, 0.040), (0.085, 0.062), (0.030, 0.060), (-0.010, 0.058)], 0.026)
	guard = prism([(-0.040, -0.004), (0.020, -0.004), (0.026, -0.052), (-0.012, -0.062), (-0.042, -0.030)], 0.012,
		holes=[[(-0.030, -0.012), (0.012, -0.012), (0.014, -0.040), (-0.016, -0.048), (-0.034, -0.026)]])
	grip = [(0.070, 0.026), (0.100, 0.030), (0.122, -0.060), (0.135, -0.108), (0.092, -0.118), (0.060, -0.050), (0.048, -0.008)]
	parts = [(frame, mat('frame', BLUED, 0.85, 0.35)), (guard, mat('guard', BLUED, 0.85, 0.35)),
		(prism(grip, 0.006, x=-0.0175), mat('wood', WOOD, 0.0, 0.5)), (prism(grip, 0.006, x=0.0175), mat('wood', WOOD, 0.0, 0.5)),
		(cyl(0.0175, 0.20, -0.040, 0.044), mat('barrel', BLUED, 0.9, 0.3)), (cyl(0.011, 0.20, -0.040, 0.018, sections=16), mat('lug', BLUED, 0.9, 0.35)),
		(cyl(0.0345, 0.062, 0.004, 0.026, sections=36), mat('cylinder', (0.05, 0.055, 0.075), 0.9, 0.3)),
		(box(0.008, 0.014, 0.012, 0, 0.062, -0.235), mat('sight', BLUED, 0.7, 0.4)), (box(0.010, 0.012, 0.014, 0, 0.064, 0.090), mat('sight', BLUED, 0.7, 0.4)),
		(prism([(0.090, 0.050), (0.110, 0.066), (0.118, 0.056), (0.098, 0.040)], 0.010), mat('hammer', BLUED, 0.9, 0.35)),
		(prism([(-0.004, -0.004), (0.004, -0.004), (0.008, -0.034), (-0.002, -0.038)], 0.006), mat('trigger', BLUED, 0.8, 0.4))]
	for i in range(6):  # 실린더 플루트(홈) 느낌의 어두운 띠
		a = i * np.pi / 3
		parts.append((box(0.010, 0.012, 0.050, 0.0335 * np.cos(a) * 0.9, 0.026 + 0.0335 * np.sin(a) * 0.9, 0.004), mat('flute', (0.015, 0.015, 0.02), 0.3, 0.7)))
	return parts, dict(length=0.40, muzzle=[0.0, 0.044, -0.24], top=0.07)


def taser():
	"""테이저: 검은 몸통, 앞쪽 노란 카트리지, 노란 슬라이드 슬롯."""
	body = prism([(-0.095, 0.060), (-0.095, 0.0), (0.060, 0.0), (0.085, 0.012), (0.085, 0.062), (0.020, 0.070), (-0.060, 0.070)], 0.040)
	grip = prism([(0.030, 0.006), (0.084, 0.006), (0.098, -0.150), (0.046, -0.158), (0.030, -0.060)], 0.038)
	guard = prism([(-0.040, 0.002), (0.034, 0.002), (0.034, -0.050), (-0.030, -0.050)], 0.012,
		holes=[[(-0.030, -0.006), (0.026, -0.006), (0.026, -0.042), (-0.022, -0.042)]])
	parts = [(body, mat('body', TASER_BLACK, 0.2, 0.6)), (grip, mat('grip', TASER_BLACK, 0.1, 0.75)), (guard, mat('guard', TASER_BLACK, 0.2, 0.6)),
		(box(0.050, 0.070, 0.070, 0, 0.035, -0.130), mat('cartridge', TASER_YELLOW, 0.1, 0.5)),
		(box(0.052, 0.012, 0.074, 0, 0.074, -0.130), mat('cartTop', (0.12, 0.12, 0.13), 0.2, 0.6)),
		(prism([(-0.050, 0.064), (-0.020, 0.064), (-0.005, 0.030), (-0.035, 0.030)], 0.042), mat('slot', TASER_YELLOW, 0.1, 0.5)),
		(prism([(-0.075, 0.064), (-0.060, 0.064), (-0.045, 0.030), (-0.060, 0.030)], 0.042), mat('slot', TASER_YELLOW, 0.1, 0.5)),
		(prism([(-0.010, -0.004), (0.000, -0.004), (0.008, -0.034), (-0.002, -0.034)], 0.008), mat('trigger', (0.08, 0.08, 0.09), 0.3, 0.5)),
		(cyl(0.014, 0.012, -0.166, 0.045, sections=20), mat('probe', (0.05, 0.05, 0.06), 0.5, 0.4)),
		(box(0.018, 0.014, 0.010, 0, 0.078, 0.060), mat('sight', (0.9, 0.9, 0.9), 0.0, 0.6))]
	return parts, dict(length=0.25, muzzle=[0.0, 0.040, -0.168], top=0.08)


def lathe(profile, sections=28):
	"""(반지름, y) 프로파일을 y축 둘레로 회전시킨 메시 (병 등)."""
	prof = np.asarray(profile, float); n = len(prof)
	ang = np.linspace(0, 2 * np.pi, sections, endpoint=False)
	verts = np.array([[r * np.cos(a), y, r * np.sin(a)] for r, y in prof for a in ang])
	faces = []
	for i in range(n - 1):
		for j in range(sections):
			a, b = i * sections + j, i * sections + (j + 1) % sections
			c, d = (i + 1) * sections + j, (i + 1) * sections + (j + 1) % sections
			faces += [[a, b, d], [a, d, c]]
	m = trimesh.Trimesh(verts, faces, process=True); m.fix_normals(); return m


def mine():
	"""M16 대인지뢰: 짙은 갈색 원통 + 윗면 신관(레버·핀·링)."""
	DRUM, RIM, FUZE = (0.16, 0.10, 0.06), (0.22, 0.16, 0.09), (0.42, 0.50, 0.58)
	drum = lathe([(0.0, -0.055), (0.060, -0.055), (0.064, -0.050), (0.064, 0.050), (0.060, 0.056), (0.0, 0.056)], 36)
	rim = lathe([(0.062, -0.058), (0.067, -0.058), (0.067, -0.048), (0.062, -0.048)], 36)
	rim2 = lathe([(0.062, 0.048), (0.067, 0.048), (0.067, 0.058), (0.062, 0.058)], 36)
	neck = lathe([(0.0, 0.056), (0.022, 0.056), (0.022, 0.078), (0.016, 0.082), (0.0, 0.082)], 20)
	parts = [(drum, mat('drum', DRUM, 0.3, 0.7)), (rim, mat('rim', RIM, 0.4, 0.6)), (rim2, mat('rim', RIM, 0.4, 0.6)), (neck, mat('fuze', FUZE, 0.7, 0.4))]
	for dx, dz in [(-0.008, 0.0), (0.008, 0.004), (0.0, -0.008)]:  # 신관 위로 솟은 안전핀·레버 느낌의 막대
		c = trimesh.creation.cylinder(radius=0.0035, height=0.032, sections=8); c.apply_translation([dx, 0.098, dz])
		parts.append((c, mat('pin', (0.6, 0.6, 0.62), 0.8, 0.35)))
	ringm = trimesh.creation.annulus(r_min=0.009, r_max=0.014, height=0.004, sections=16)
	ringm.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 1, 0])); ringm.apply_translation([0.032, 0.070, 0.0])
	parts.append((ringm, mat('ring', (0.7, 0.7, 0.72), 0.9, 0.3)))
	return parts, dict(length=0.14, muzzle=[0.0, 0.1, 0.0], top=0.1)


def dynamite():
	RED, BAND = (0.78, 0.10, 0.05), (0.03, 0.03, 0.035)
	parts = []
	for dx, dz in [(-0.021, -0.012), (0.021, -0.012), (0.0, 0.026)]:
		m = trimesh.creation.cylinder(radius=0.021, height=0.20, sections=20); m.apply_translation([dx, 0.0, dz])
		m.apply_transform(trimesh.transformations.rotation_matrix(-np.pi / 2, [1, 0, 0]))  # 세로(y) 방향으로
		parts.append((m, mat('stick', RED, 0.0, 0.45)))
	for y in (-0.055, 0.045):
		b = trimesh.creation.cylinder(radius=0.052, height=0.022, sections=24)
		b.apply_transform(trimesh.transformations.rotation_matrix(-np.pi / 2, [1, 0, 0])); b.apply_translation([0, y, 0.005])
		parts.append((b, mat('band', BAND, 0.0, 0.7)))
	for i, (dx, dy) in enumerate([(0.0, 0.112), (0.006, 0.128), (0.014, 0.142), (0.024, 0.152)]):
		c = trimesh.creation.cylinder(radius=0.004, height=0.024, sections=8); c.apply_translation([dx, dy, 0.0])
		parts.append((c, mat('fuse', (0.55, 0.5, 0.42), 0.0, 0.9)))
	spark = trimesh.creation.icosphere(subdivisions=1, radius=0.009); spark.apply_translation([0.03, 0.162, 0.0])
	sm = mat('spark', (1.0, 0.6, 0.15), 0.0, 0.4); sm.emissiveFactor = [3.0, 1.6, 0.4]
	parts.append((spark, sm))
	return parts, dict(length=0.26, muzzle=[0.0, 0.16, 0.0], top=0.16)


def molotov():
	prof = [(0.0, -0.10), (0.028, -0.10), (0.034, -0.092), (0.034, 0.015), (0.030, 0.042), (0.017, 0.072), (0.014, 0.100), (0.0175, 0.108), (0.0, 0.108)]
	glass = lathe(prof)
	label = lathe([(0.0345, -0.045), (0.0352, -0.045), (0.0352, 0.0), (0.0345, 0.0)], 28)
	band = lathe([(0.0178, 0.088), (0.0188, 0.088), (0.0188, 0.094), (0.0178, 0.094)], 20)
	knot = trimesh.creation.cylinder(radius=0.02, height=0.012, sections=10)
	knot.apply_transform(trimesh.transformations.rotation_matrix(-np.pi / 2, [1, 0, 0])); knot.apply_translation([0, 0.100, 0])
	rag = prism([(-0.004, 0.104), (0.004, 0.104), (0.020, 0.150), (0.040, 0.170), (0.062, 0.164), (0.040, 0.150), (0.024, 0.128)], 0.014)
	flame = trimesh.creation.icosphere(subdivisions=1, radius=0.014); flame.apply_translation([0.056, 0.172, 0.0])
	fm = mat('flame', (1.0, 0.55, 0.1), 0.0, 0.5); fm.emissiveFactor = [3.0, 1.4, 0.3]
	parts = [(glass, mat('glass', (0.22, 0.09, 0.04), 0.0, 0.18)), (label, mat('label', (0.92, 0.58, 0.22), 0.0, 0.6)), (band, mat('neck', (0.8, 0.2, 0.1), 0.0, 0.6)),
		(knot, mat('knot', (0.35, 0.33, 0.3), 0.0, 0.85)), (rag, mat('rag', (0.5, 0.42, 0.3), 0.0, 0.9)), (flame, fm)]
	return parts, dict(length=0.28, muzzle=[0.0, 0.17, 0.0], top=0.17)



def zlathe(profile, y=0.0, x=0.0, sections=32):
	"""(반지름, z) 프로파일을 z축(총구 방향) 둘레로 회전한 메시. 앞 = -z."""
	m = lathe([(r, z) for r, z in profile], sections)
	m.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0]))
	m.apply_translation([x, y, 0]); m.fix_normals(); return m


def rpg():
	"""RPG-7: 올리브 발사관 + 나무 열 차폐대 + 앞으로 튀어나온 탄두 + 뒤 나팔. 앞 = -z."""
	OLIVE, WOODRPG, TAN = (0.22, 0.26, 0.15), (0.40, 0.24, 0.12), (0.30, 0.24, 0.15)
	Y = 0.07
	tube = zlathe([(0.0, 0.32), (0.031, 0.32), (0.031, -0.36), (0.0, -0.36)], Y)
	flare = zlathe([(0.0, 0.50), (0.052, 0.50), (0.047, 0.44), (0.031, 0.32), (0.0, 0.32)], Y)
	warhead = zlathe([(0.0, -0.34), (0.026, -0.34), (0.034, -0.42), (0.060, -0.50), (0.064, -0.56), (0.050, -0.64), (0.026, -0.72), (0.012, -0.76), (0.0, -0.77)], Y)
	ring_front = zlathe([(0.0, -0.36), (0.040, -0.36), (0.040, -0.39), (0.0, -0.39)], Y)
	shield = zlathe([(0.0, -0.02), (0.039, -0.02), (0.039, -0.27), (0.0, -0.27)], Y)
	band = [zlathe([(0.0, z), (0.042, z), (0.042, z - 0.016), (0.0, z - 0.016)], Y) for z in (-0.02, -0.27)]
	grip = prism([(0.07, 0.03), (0.095, 0.03), (0.11, -0.12), (0.05, -0.125), (0.04, 0.0)], 0.032, x=0.0)
	fgrip = prism([(-0.14, 0.03), (-0.09, 0.03), (-0.085, -0.10), (-0.145, -0.105)], 0.03)
	guard = prism([(0.0, 0.02), (0.07, 0.02), (0.07, 0.005), (0.015, -0.03)], 0.012)
	rail = box(0.018, 0.012, 0.16, 0, Y + 0.037, 0.18)
	body = box(0.03, 0.03, 0.05, 0, Y + 0.052, 0.20)
	dot = cyl(0.014, 0.07, 0.24, Y + 0.075, sections=16)
	lens = cyl(0.0115, 0.004, 0.172, Y + 0.075, sections=16)
	parts = [(tube, mat('tube', OLIVE, 0.55, 0.5)), (flare, mat('flare', OLIVE, 0.55, 0.5)), (warhead, mat('warhead', (0.16, 0.18, 0.12), 0.6, 0.45)),
		(ring_front, mat('ring', BLACK, 0.7, 0.4)), (shield, mat('shield', WOODRPG, 0.0, 0.72)), (grip, mat('grip', TAN, 0.0, 0.65)), (fgrip, mat('grip', TAN, 0.0, 0.65)),
		(guard, mat('guard', STEEL, 0.9, 0.4)), (rail, mat('rail', BLACK, 0.8, 0.4)), (body, mat('rail', BLACK, 0.8, 0.4)), (dot, mat('dot', BLACK, 0.8, 0.35)),
		(lens, mat('lens', (0.9, 0.12, 0.1), 0.2, 0.2))]
	parts += [(b, mat('band', BLACK, 0.8, 0.4)) for b in band]
	return parts, dict(length=1.1, muzzle=[0.0, Y, -0.77], top=Y + 0.09)


def launcher():
	"""M-GL: 회전식 유탄 발사기 — 둥근 탄창통 + 포신 + 개머리판 + 붉은 점 조준경. 앞 = -z."""
	DARK, POLY = (0.10, 0.11, 0.12), (0.06, 0.065, 0.07)
	Y = 0.06
	drum = zlathe([(0.0, 0.06), (0.062, 0.06), (0.066, 0.05), (0.066, -0.11), (0.062, -0.12), (0.0, -0.12)], Y)
	barrel = zlathe([(0.0, -0.12), (0.026, -0.12), (0.026, -0.46), (0.032, -0.47), (0.032, -0.52), (0.0, -0.52)], Y)
	shroud = zlathe([(0.0, -0.12), (0.041, -0.12), (0.041, -0.30), (0.0, -0.30)], Y)
	muz = zlathe([(0.0, -0.52), (0.038, -0.52), (0.038, -0.545), (0.0, -0.545)], Y)
	recv = zlathe([(0.0, 0.06), (0.052, 0.06), (0.056, 0.10), (0.056, 0.20), (0.046, 0.24), (0.0, 0.24)], Y)
	stock = zlathe([(0.0, 0.22), (0.034, 0.22), (0.040, 0.30), (0.046, 0.40), (0.044, 0.46), (0.0, 0.46)], Y - 0.012)
	pad = zlathe([(0.0, 0.45), (0.050, 0.45), (0.052, 0.47), (0.040, 0.485), (0.0, 0.485)], Y - 0.012)
	grip = prism([(0.10, Y - 0.04), (0.145, Y - 0.04), (0.16, Y - 0.19), (0.095, Y - 0.19)], 0.034)
	fgrip = prism([(-0.17, Y - 0.04), (-0.11, Y - 0.04), (-0.105, Y - 0.17), (-0.17, Y - 0.17)], 0.032)
	guard = prism([(0.02, Y - 0.05), (0.10, Y - 0.05), (0.10, Y - 0.07), (0.035, Y - 0.095)], 0.012)
	rail = box(0.02, 0.012, 0.30, 0, Y + 0.060, 0.02)
	body = box(0.032, 0.03, 0.05, 0, Y + 0.081, 0.06)
	dot = cyl(0.015, 0.075, 0.10, Y + 0.104, sections=16)
	lens = cyl(0.0125, 0.004, 0.027, Y + 0.104, sections=16)
	parts = [(drum, mat('drum', (0.34, 0.35, 0.37), 0.9, 0.3)), (barrel, mat('barrel', DARK, 0.85, 0.35)), (shroud, mat('shroud', POLY, 0.3, 0.55)), (muz, mat('muzzle', (0.2, 0.2, 0.22), 0.9, 0.3)),
		(recv, mat('recv', POLY, 0.3, 0.55)), (stock, mat('stock', POLY, 0.2, 0.6)), (pad, mat('pad', BLACK, 0.0, 0.9)), (grip, mat('grip', POLY, 0.1, 0.7)),
		(fgrip, mat('grip', POLY, 0.1, 0.7)), (guard, mat('guard', POLY, 0.3, 0.5)), (rail, mat('rail', BLACK, 0.8, 0.4)), (body, mat('rail', BLACK, 0.8, 0.4)),
		(dot, mat('dot', BLACK, 0.8, 0.35)), (lens, mat('lens', (0.9, 0.12, 0.1), 0.2, 0.2))]
	for i in range(6):  # 탄창통 홈
		a = i * np.pi / 3
		parts.append((box(0.012, 0.012, 0.15, 0.067 * np.cos(a), Y + 0.067 * np.sin(a), -0.03), mat('groove', BLACK, 0.7, 0.4)))
	return parts, dict(length=1.0, muzzle=[0.0, Y, -0.545], top=Y + 0.13)


MODELS = {'rpg': rpg, 'launcher': launcher, 'snowball': snowball, 'crossbow': crossbow, 'timber': timber_axe, 'c4': c4, 'bow': bow, 'arrow': arrow, 'spear': spear, 'mine': mine, 'sprayer': sprayer, 'revolver': revolver, 'taser': taser, 'pistol': suppressed_pistol, 'eagle': heavy_pistol, 'dagger': throwing_knife, 'axe': axe, 'knife': talon_knife, 'katana': katana, 'dynamite': dynamite, 'molotov': molotov}

if __name__ == '__main__':
	os.makedirs(OUT, exist_ok=True)
	meta_path = os.path.join(OUT, 'models.json')
	meta = json.load(open(meta_path)) if os.path.exists(meta_path) else {}
	for name, fn in MODELS.items():
		if ONLY and name not in ONLY: continue
		parts, m = fn()
		scene = trimesh.Scene()
		for i, (g, mt) in enumerate(parts):
			g.visual = trimesh.visual.TextureVisuals(material=mt)
			scene.add_geometry(g, node_name=f'{name}{i}', geom_name=f'{name}{i}')
		path = os.path.join(OUT, f'{name}.glb'); scene.export(path)
		meta[name] = dict(file=f'models/{name}.glb', faces=int(sum(len(g.faces) for g, _ in parts)), **m)
		print(f'{name}: {meta[name]["faces"]} faces, {os.path.getsize(path) / 1024:.0f} KB')
	json.dump(meta, open(meta_path, 'w'), indent=1)
