// Run with node tool/sync_web.cjs after installing the chess-web dependencies.
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const web = path.resolve(root, '../../frontend/chess-web');
const webRequire = require('node:module').createRequire(path.join(web, 'package.json'));
const react = webRequire('react');
const { renderToStaticMarkup } = webRequire('react-dom/server');
const { outputFiles } = webRequire('esbuild').buildSync({
  entryPoints: [path.join(web, 'src/components/ChessPiece3D.tsx')],
  write: false, platform: 'node', format: 'cjs', jsx: 'automatic',
});
const component = {};
new Function('module', 'require', outputFiles[0].text)(component, webRequire);
const assets = path.join(root, 'assets/pieces');
fs.mkdirSync(assets, { recursive: true });
for (const color of 'wb') {
  for (const type of 'pnbrqk') {
    const markup = renderToStaticMarkup(react.createElement(component.exports.ChessPiece3D, {color, type}));
    const svg = markup.replace(/<svg[^>]*>/, '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">')
      .replace(/(fill|stroke)="rgba\((\d+),(\d+),(\d+),([\d.]+)\)"/g,
        (_, attr, r, g, b, a) => attr + '="rgb(' + [r,g,b].join(',') + ')" ' + attr + '-opacity="' + a + '"');
    fs.writeFileSync(path.join(assets, color + type + '.svg'), svg);
  }
}
fs.copyFileSync(path.join(web,'public/sounds/move.mp3'), path.join(root,'assets/move.mp3'));
