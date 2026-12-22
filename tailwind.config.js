/** Tailwind CSS settings for CrossX.
 *  Colours are sampled from the UI prototype (slides 17-18 of the presentation):
 *  near-black background, dark cards, red buttons, gold prices, mono numbers.
 *  Rebuild assets/css/app.css after changing classes in any PHP file:
 *    npx tailwindcss@3 -i assets/css/input.css -o assets/css/app.css --minify
 */
module.exports = {
  content: ['./src/**/*.php', './functions/**/*.php'],
  // Built from PHP variables (alert-<?= type ?>, badge-<?= status ?>), so Tailwind cannot see them
  safelist: ['alert-success', 'alert-danger',
             'badge-pending', 'badge-completed', 'badge-cancelled', 'badge-failed'],
  theme: {
    extend: {
      colors: {
        ink: {
          DEFAULT: '#0a0a0c',   // page background
          side:    '#0e0e10',   // sidebar
          card:    '#141416',   // cards
          soft:    '#1c1b20',   // boxes inside cards, inputs
          line:    '#232327',   // borders
        },
        brand: { DEFAULT: '#d01c2b', dark: '#a81522', soft: '#2b0e12' },   // CrossX red
        gold:  { DEFAULT: '#e6c15a', dim: '#a3883d' },
        up:    '#34c77b',   // price up / profit
        down:  '#f0525f',   // price down / loss
        muted: '#9a9aa3',
      },
      fontFamily: {
        sans: ['Inter', 'system-ui', '-apple-system', 'Segoe UI', 'Roboto', 'Arial', 'sans-serif'],
        mono: ['"JetBrains Mono"', 'ui-monospace', 'SFMono-Regular', 'Consolas', 'monospace'],
      },
    },
  },
  plugins: [],
};
