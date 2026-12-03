import { defineConfig } from 'vite';
// GitHub Pages 같은 하위 경로 배포를 위해 상대 경로 사용
export default defineConfig({ base: process.env.BASE_PATH ?? './', build: { chunkSizeWarningLimit: 900 } });
