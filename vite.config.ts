import { defineConfig } from "vite";

export default defineConfig({
  publicDir: false,
  build: {
    outDir: "_site",
    emptyOutDir: true,
    rollupOptions: {
      input: {
        legacy: "index.html",
        prototype: "prototype.html",
      },
    },
  },
  server: {
    host: "0.0.0.0",
  },
});
