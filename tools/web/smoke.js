// Headless-Chrome smoke test for the Godot 4 Web export.
//
// Usage:
//   node tools/web/smoke.js <url> <screenshot-path>
//
// Why puppeteer-core (and not just `chrome --screenshot`):
//   Chrome's --screenshot fires on the `load` event, which for a Godot Web
//   build is BEFORE wasm has finished streaming. The captured PNG is just
//   the loader page, not the booted game. Headless Chrome needs CDP-level
//   wait-for-console-message logic to capture the post-boot state.
//
// What this asserts:
//   1. No fatal JS errors during boot (Uncaught / ReferenceError / TypeError
//      / WebAssembly aborts).
//   2. Godot's loader prints "Godot Engine v4.<something>" to the page
//      console — proves the wasm instantiated and the engine started.
//   3. The post-boot screenshot is > 5 KB (a blank canvas would be ~2 KB).
//
// puppeteer-core uses your system Chrome (does NOT download Chromium).
// We discover the Chrome binary via the standard macOS / Linux paths.

const puppeteer = require('puppeteer-core');
const fs = require('fs');

const CHROME_PATHS = [
    process.env.CHROME,
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
];

function findChrome() {
    for (const p of CHROME_PATHS) {
        if (p && fs.existsSync(p)) return p;
    }
    throw new Error('Chrome not found. Set $CHROME or install Google Chrome.');
}

const TIMEOUT_MS = 60_000;

async function main() {
    const [url, shotPath] = process.argv.slice(2);
    if (!url || !shotPath) {
        console.error('usage: node smoke.js <url> <screenshot-path>');
        process.exit(2);
    }

    const browser = await puppeteer.launch({
        executablePath: findChrome(),
        headless: 'new',
        args: [
            '--no-sandbox',
            '--enable-unsafe-swiftshader',  // headless WebGL2 fallback (Godot needs WebGL2)
            '--window-size=960,540',
        ],
        defaultViewport: { width: 960, height: 540 },
    });

    const page = await browser.newPage();

    const consoleMessages = [];
    const pageErrors = [];

    page.on('console', (msg) => consoleMessages.push(`[${msg.type()}] ${msg.text()}`));
    page.on('pageerror', (err) => pageErrors.push(err.toString()));

    let bootedDeferred;
    const bootedPromise = new Promise((resolve) => { bootedDeferred = resolve; });
    page.on('console', (msg) => {
        if (/Godot Engine v4\./.test(msg.text())) bootedDeferred(msg.text());
    });

    await page.goto(url, { waitUntil: 'load', timeout: TIMEOUT_MS });

    let bootedLine;
    try {
        bootedLine = await Promise.race([
            bootedPromise,
            new Promise((_, rej) => setTimeout(() => rej(new Error('boot-timeout')), TIMEOUT_MS)),
        ]);
    } catch (e) {
        console.error('FAIL: Godot did not log "Godot Engine v4.<...>" within 60 s.');
        console.error('Last 30 console messages:');
        consoleMessages.slice(-30).forEach((m) => console.error('  ' + m));
        if (pageErrors.length) {
            console.error('pageerror events:');
            pageErrors.forEach((e) => console.error('  ' + e));
        }
        await browser.close();
        process.exit(1);
    }

    const fatal = consoleMessages.find((m) =>
        /\[error\]/.test(m) && /Uncaught|ReferenceError|TypeError|WebAssembly.*(failed|aborted|Error)/.test(m)
    ) || pageErrors[0];
    if (fatal) {
        console.error('FAIL: fatal JS error during boot:');
        console.error('  ' + fatal);
        await browser.close();
        process.exit(1);
    }

    // Let the engine paint one or two frames after the banner.
    await new Promise((r) => setTimeout(r, 1500));

    await page.screenshot({ path: shotPath, type: 'png' });
    const size = fs.statSync(shotPath).size;
    if (size < 5120) {
        console.error(`FAIL: screenshot only ${size} B — canvas likely blank.`);
        await browser.close();
        process.exit(1);
    }

    await browser.close();

    console.log(`OK: ${bootedLine}`);
    console.log(`    screenshot: ${shotPath} (${size} B)`);
}

main().catch((err) => {
    console.error('FAIL:', err.message || err);
    process.exit(1);
});
