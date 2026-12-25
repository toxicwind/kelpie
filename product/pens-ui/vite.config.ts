import { defineConfig } from "vite";
import { svelte } from "@sveltejs/vite-plugin-svelte";

export default defineConfig({
	plugins: [svelte()],
	server: {
		host: "127.0.0.1",
		port: Number(process.env.PENS_UI_PORT ?? 25230),
		strictPort: true,
	},
	build: {
		outDir: "dist",
	},
});
