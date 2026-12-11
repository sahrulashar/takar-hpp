import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// Hasil build disajikan Django di /static/ (lihat backend/situs/settings.py).
// Saat `npm run dev`, panggilan /api diteruskan ke Django di port 8000.
export default defineConfig(({ command }) => ({
  plugins: [react()],
  base: command === "build" ? "/static/" : "/",
  // Jangan tanam file kecil (font) sebagai data: URI, supaya CSP font-src 'self' cukup.
  build: { assetsInlineLimit: 0 },
  server: {
    proxy: { "/api": "http://127.0.0.1:8000" },
  },
}));
