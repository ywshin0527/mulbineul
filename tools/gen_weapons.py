#!/usr/bin/env python3
"""참고 사진 → 입체 GLB 무기 모델 생성기.

사진에서 실루엣을 뽑아 거리 변환으로 부풀린 볼륨(마칭 큐브)을 만들고,
사진을 베이스컬러 텍스처로, 색 분류로 금속/거칠기/발광 맵과 노멀 맵을 파생한다.
사용: tools/.venv/bin/python tools/gen_weapons.py <사진 폴더> [출력 폴더]
필요: numpy pillow opencv-python-headless scikit-image trimesh fast-simplification
"""
import json, sys, os
import cv2, numpy as np, trimesh, fast_simplification
from PIL import Image
from scipy import ndimage as ndi
from skimage import measure

SRC = sys.argv[1] if len(sys.argv) > 1 else 'images'
OUT = sys.argv[2] if len(sys.argv) > 2 else 'public/models'

# id: 파일, 크롭(x0,y0,x1,y1), 회전(도, 반시계), 총구 방향, 실제 길이(m), 손 위치(총구에서 길이 비율),
#     반두께(mm), 지울 영역[(x0,y0,x1,y1)], 발광 여부, 목표 삼각형 수
SPECS = {
	'stg':      dict(file='1.webp', crop=None, rot=0, muzzle='left', length=0.94, hold=0.62, half_mm=17, erase=[], glow=False),
	'sniper':   dict(file='2.jpg', crop=(0, 40, 559, 205), rot=0, muzzle='left', length=1.15, hold=0.68, half_mm=14, erase=[(500, 0, 559, 36)], glow=False, thresh=80),
	'musket':   dict(file='3.jpg', crop=(0, 120, 480, 240), rot=0, muzzle='right', length=1.5, hold=0.70, half_mm=15, erase=[], glow=False),
	'airsoft':  dict(file='4.jpg', crop=(5, 150, 355, 275), rot=0, muzzle='left', length=0.85, hold=0.72, half_mm=15, erase=[], glow=False),
	'ecannon':  dict(file='5.webp', crop=None, rot=0, muzzle='right', length=0.8, hold=0.76, half_mm=40, erase=[], glow=True),
	'beam':     dict(file='6.jpg', crop=None, rot=0, muzzle='left', length=1.2, hold=0.45, half_mm=22, erase=[], glow=True),
	'shotgun':  dict(file='7.jpg', crop=None, rot=21, muzzle='left', length=1.0, hold=0.60, half_mm=18, erase=[], glow=False, thresh=60, lum_max=140, open=3),
	'rpg':      dict(file='rpg.webp', crop=None, rot=0, muzzle='right', length=0.95, hold=0.78, half_mm=42, erase=[], glow=False),
	'launcher': dict(file='launcher.webp', crop=None, rot=0, muzzle='right', length=1.0, hold=0.70, half_mm=17, erase=[], glow=False),
}
TARGET_FACES = 24000


def load(spec):
	im = np.array(Image.open(os.path.join(SRC, spec['file'])).convert('RGBA'))
	rgb, alpha = im[:, :, :3].copy(), im[:, :, 3]
	has_alpha = alpha.min() < 250
	if spec['crop']:
		x0, y0, x1, y1 = spec['crop']; rgb, alpha = rgb[y0:y1, x0:x1], alpha[y0:y1, x0:x1]
	if spec['rot']:
		h, w = rgb.shape[:2]; c = (w / 2, h / 2)
		M = cv2.getRotationMatrix2D(c, spec['rot'], 1.0)
		cos, sin = abs(M[0, 0]), abs(M[0, 1]); nw, nh = int(h * sin + w * cos), int(h * cos + w * sin)
		M[0, 2] += nw / 2 - c[0]; M[1, 2] += nh / 2 - c[1]
		rgb = cv2.warpAffine(rgb, M, (nw, nh), borderValue=(255, 255, 255))
		alpha = cv2.warpAffine(alpha, M, (nw, nh), borderValue=0)
	return rgb, alpha, has_alpha


def silhouette(rgb, alpha, has_alpha, erase, thresh=45, lum_max=None):
	if has_alpha:
		m = alpha > 40
	else:
		m = np.linalg.norm(255 - rgb.astype(int), axis=2) > thresh  # 흰 배경과의 거리
	if lum_max:  # 밝고 무채색인 그림자를 제외 (어두운 금속/채도 높은 목재만 남김)
		hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
		m &= (hsv[:, :, 2] < lum_max) | (hsv[:, :, 1] > 70)
	m = m.astype(np.uint8)
	for x0, y0, x1, y1 in erase: m[y0:y1, x0:x1] = 0
	m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
	n, lab, st, _ = cv2.connectedComponentsWithStats(m, 8)
	big = st[1:, 4].max()
	keep = np.zeros_like(m)
	for k in range(1, n):
		if st[k, 4] >= big * 0.02: keep[lab == k] = 1
	inv = (1 - keep).astype(np.uint8)  # 작은 구멍은 메운다
	n, lab, st, _ = cv2.connectedComponentsWithStats(inv, 4)
	for k in range(1, n):
		if st[k, 4] < 30: keep[lab == k] = 1
	x, y, w, h = cv2.boundingRect(keep)
	return keep, (x, y, w, h)


def fill_background(rgb, mask):
	core = cv2.erode(mask, np.ones((3, 3), np.uint8))
	idx = ndi.distance_transform_edt(core == 0, return_distances=False, return_indices=True)
	return rgb[idx[0], idx[1]]


def build(name, spec):
	rgb, alpha, has_alpha = load(spec)
	mask, (bx, by, bw, bh) = silhouette(rgb, alpha, has_alpha, spec['erase'], spec.get('thresh', 45), spec.get('lum_max'))
	if spec.get('open'): mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((spec['open'],) * 2, np.uint8)); mask, (bx, by, bw, bh) = silhouette(rgb, alpha, True if False else has_alpha, spec['erase'], spec.get('thresh', 45)) if False else (mask, cv2.boundingRect(mask))
	pad = 4
	x0, y0, x1, y1 = max(0, bx - pad), max(0, by - pad), min(rgb.shape[1], bx + bw + pad), min(rgb.shape[0], by + bh + pad)
	rgb, mask = rgb[y0:y1, x0:x1], mask[y0:y1, x0:x1]
	H, W = mask.shape
	mpp = spec['length'] / bw  # 픽셀당 미터
	half_px = max(2.0, spec['half_mm'] / 1000 / mpp)

	# --- 볼륨: h(x,y) = 거리 변환(둥근 단면), 두께 상한 ---
	dt = cv2.distanceTransform(mask, cv2.DIST_L2, 5)
	h = np.minimum(dt, half_px)
	h = cv2.GaussianBlur(h, (0, 0), 1.2)
	h = np.where(mask > 0, np.maximum(h, 0.9), -1.0)
	D = int(2 * half_px) + 6
	zs = np.arange(D) - (D - 1) / 2
	V = h[None, :, :] - np.abs(zs)[:, None, None]
	V = np.where(mask[None] > 0, V, -1.0)
	V = np.pad(V, 1, constant_values=-1.0)
	verts, faces, _, _ = measure.marching_cubes(V, level=0.0)
	verts -= 1  # 패딩 보정 (z, y, x)
	vz, vy, vx = verts[:, 0] - (D - 1) / 2, verts[:, 1], verts[:, 2]

	# --- 좌표 변환: 총구 -z, 위 +y, 손 위치가 원점 ---
	cx_px = bx - x0 + (bw * spec['hold'] if spec['muzzle'] == 'left' else bw * (1 - spec['hold']))
	cy_px = (by - y0) + bh / 2
	fwd = (vx - cx_px) if spec['muzzle'] == 'left' else (cx_px - vx)
	P = np.stack([vz * mpp, -(vy - cy_px) * mpp, fwd * mpp], axis=1)
	m = trimesh.Trimesh(P, faces, process=True)
	if len(m.faces) > TARGET_FACES:
		v2, f2 = fast_simplification.simplify(np.asarray(m.vertices), np.asarray(m.faces), target_reduction=1 - TARGET_FACES / len(m.faces))
		m = trimesh.Trimesh(v2, f2, process=True)
	m.fix_normals()
	# 평면 투영 UV (역변환)
	fw = m.vertices[:, 2]; px = (cx_px + fw / mpp) if spec['muzzle'] == 'left' else (cx_px - fw / mpp)
	py = cy_px - m.vertices[:, 1] / mpp
	uv = np.stack([np.clip(px / W, 0, 1), 1.0 - np.clip(py / H, 0, 1)], axis=1)  # trimesh는 glTF 내보낼 때 v를 뒤집는다

	# --- 텍스처 ---
	base = fill_background(rgb, mask)
	hsv = cv2.cvtColor(base, cv2.COLOR_RGB2HSV).astype(float)
	Hh, S, Vv = hsv[:, :, 0], hsv[:, :, 1], hsv[:, :, 2]
	wood = (Hh >= 5) & (Hh <= 24) & (S > 85) & (Vv > 40)
	wood = cv2.GaussianBlur(wood.astype(np.float32), (0, 0), 1.2) > 0.5
	lum = Vv / 255.0
	metal = np.where(wood, 0.0, 0.8 if not spec['glow'] else 0.55)
	rough = np.where(wood, 0.62, 0.5 - 0.28 * lum)
	mr = np.zeros((H, W, 3), np.uint8)
	mr[:, :, 1] = np.clip(rough * 255, 0, 255); mr[:, :, 2] = np.clip(metal * 255, 0, 255)
	gray = cv2.GaussianBlur(cv2.cvtColor(base, cv2.COLOR_RGB2GRAY).astype(np.float32) / 255, (0, 0), 0.8)
	gx, gy = cv2.Sobel(gray, cv2.CV_32F, 1, 0, ksize=3), cv2.Sobel(gray, cv2.CV_32F, 0, 1, ksize=3)
	nrm = np.stack([-gx * 2.0, -gy * 2.0, np.ones_like(gx)], axis=2); nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
	nrm = ((nrm * 0.5 + 0.5) * 255).astype(np.uint8)
	up = lambda a: cv2.resize(a, (W * 2, H * 2), interpolation=cv2.INTER_CUBIC)
	mat = trimesh.visual.material.PBRMaterial(
		baseColorTexture=Image.fromarray(up(base)), metallicRoughnessTexture=Image.fromarray(up(mr)),
		normalTexture=Image.fromarray(up(nrm)), metallicFactor=1.0, roughnessFactor=1.0, name=name)
	if spec['glow']:
		em = (Hh >= 78) & (Hh <= 100) & (S > 110) & (Vv > 160)
		emm = cv2.GaussianBlur(em.astype(np.float32), (0, 0), 0.8)[:, :, None]
		mat.emissiveTexture = Image.fromarray(up((base * emm).astype(np.uint8)))
		mat.emissiveFactor = [1.6, 1.6, 1.6]
	m.visual = trimesh.visual.TextureVisuals(uv=uv, material=mat)

	path = os.path.join(OUT, f'{name}.glb')
	m.export(path)
	# 총구 위치 (모델 좌표)
	cols = np.where(mask.any(axis=0))[0]
	mx = cols.min() if spec['muzzle'] == 'left' else cols.max()
	rows = np.where(mask[:, mx])[0]
	mz = -(abs(mx - cx_px)) * mpp
	meta = dict(file=f'models/{name}.glb', length=spec['length'], muzzle=[0, float(-(rows.mean() - cy_px) * mpp), float(mz)],
		top=float(-(np.where(mask.any(axis=1))[0].min() - cy_px) * mpp), faces=int(len(m.faces)))
	print(f'{name}: {len(m.faces)} faces, {os.path.getsize(path) / 1024:.0f} KB, {W}x{H}px, mpp={mpp * 1000:.2f}mm')
	return meta


if __name__ == '__main__':
	os.makedirs(OUT, exist_ok=True)
	only = sys.argv[3:] or list(SPECS)
	meta = {}
	if os.path.exists(os.path.join(OUT, 'models.json')): meta = json.load(open(os.path.join(OUT, 'models.json')))
	for n in only: meta[n] = build(n, SPECS[n])
	json.dump(meta, open(os.path.join(OUT, 'models.json'), 'w'), indent=1)
