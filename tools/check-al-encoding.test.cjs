'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync, execFileSync } = require('node:child_process');
const checker = path.join(__dirname, 'check-al-encoding.cjs');

function fixture(t) {
    const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'al-encoding-'));
    t.after(() => fs.rmSync(directory, { recursive: true, force: true }));
    for (const folder of ['app/nested', 'test/nested']) fs.mkdirSync(path.join(directory, folder), { recursive: true });
    return directory;
}

function check(cwd, ...args) {
    return spawnSync(process.execPath, [checker, ...args], { cwd, encoding: 'utf8' });
}

test('accepts real emoji, Icelandic, BOM and CRLF in both trees', t => {
    const cwd = fixture(t);
    for (const folder of ['app', 'test']) fs.writeFileSync(path.join(cwd, folder, 'nested/valid.al'), '\ufeff⚠️ 📋 ❌ 🏢 🔴 Áætlun Þór æð ö\r\n');
    const result = check(cwd);
    assert.equal(result.status, 0, result.stderr);
    assert.match(result.stdout, /2 files checked, 0 failures/);
});

for (const folder of ['app', 'test']) {
    for (const pattern of ['\u00f0\u0178', '\u00e2\u0161', '\u00e2\u0152', '\u00e2\u0153']) {
        test(`rejects ${JSON.stringify(pattern)} under ${folder}`, t => {
            const cwd = fixture(t);
            fs.writeFileSync(path.join(cwd, folder, 'nested/broken.al'), `first line\n${pattern}`);
            const result = check(cwd);
            assert.equal(result.status, 1);
            assert.match(result.stderr, /broken\.al:2: corrupt emoji sequence/);
        });
    }
}

test('rejects invalid UTF-8', t => {
    const cwd = fixture(t);
    fs.writeFileSync(path.join(cwd, 'app/invalid.al'), Buffer.from([0xc3, 0x28]));
    assert.match(check(cwd).stderr, /invalid UTF-8/);
    assert.equal(check(cwd).status, 1);
});

test('staged check rejects corrupt index even when working file is repaired; staged deletions pass', t => {
    const cwd = fixture(t);
    const git = args => execFileSync('git', args, { cwd, stdio: 'pipe' });
    git(['init', '--quiet']);
    fs.writeFileSync(path.join(cwd, 'test/nested/file with spaces.al'), '\u00f0\u0178');
    git(['add', '.']);
    fs.writeFileSync(path.join(cwd, 'test/nested/file with spaces.al'), '📋');
    assert.equal(check(cwd, '--staged').status, 1);
    assert.equal(check(cwd).status, 0);
    git(['add', '.']);
    fs.writeFileSync(path.join(cwd, 'test/nested/file with spaces.al'), '\u00e2\u0161');
    assert.equal(check(cwd, '--staged').status, 0);
    git(['rm', '-f', '--cached', 'test/nested/file with spaces.al']);
    assert.equal(check(cwd, '--staged').status, 0);
});
