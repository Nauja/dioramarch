import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  base: './',
  // Found only when the export starts its worker; Vite would then reload the page in the middle of it.
  optimizeDeps: { include: ['meshoptimizer/simplifier'] },
  worker: { format: 'es' },
});
