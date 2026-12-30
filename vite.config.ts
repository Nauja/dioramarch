import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  base: './',
  // Found only when the export starts its worker; Vite would then reload the page in the middle of it.
  optimizeDeps: { include: ['meshoptimizer/simplifier'] },
  worker: { format: 'es' },
  // The addresses of the recordings go in one file, fetched when the narrator first speaks, not one file each.
  build: { rollupOptions: { output: { manualChunks: id => id.includes('/src/narration/') ? 'narration' : undefined } } },
});
