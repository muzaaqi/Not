import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
	envDir: '../..',
	resolve: {
		tsconfigPaths: true,
	},
	plugins: [tailwindcss(), react()],
	server: {
		port: 3002,
		strictPort: true,
		watch: {
			ignored: ['**/src-tauri/**'],
		},
	},
})
