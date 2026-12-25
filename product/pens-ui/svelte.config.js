import { svelte } from "@sveltejs/vite-plugin-svelte";

export default {
	compilerOptions: {
		// iframes inside {#if} blocks must not warn about reactivity trade-offs
		compatibility: { componentApi: 4 },
	},
};
