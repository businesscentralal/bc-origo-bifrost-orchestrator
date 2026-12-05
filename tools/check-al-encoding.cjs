#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');

// UTF-8 misread as Windows-1252, then saved as UTF-8 (issue #294).
const forbidden = ['\u00f0\u0178', '\u00e2\u0161', '\u00e2\u0152', '\u00e2\u0153'];
const decoder = new TextDecoder('utf-8', { fatal: true });
const staged = process.argv.includes('--staged');
const git = args => execFileSync('git', args, { maxBuffer: 32 * 1024 * 1024 });

function walk(directory) {
    if (!fs.existsSync(directory)) return [];
    return fs.readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
        const file = path.join(directory, entry.name);
        return entry.isDirectory() ? walk(file) : file.endsWith('.al') ? [file] : [];
    });
}

try {
    const files = staged
        ? git(['ls-files', '--cached', '-z', '--', 'app/', 'test/']).toString('utf8').split('\0').filter(file => file.endsWith('.al'))
        : [...walk('app'), ...walk('test')];
    let failures = 0;
    for (const file of files) {
        const bytes = staged ? git(['show', `:${file}`]) : fs.readFileSync(file);
        let source;
        try {
            source = decoder.decode(bytes);
        } catch {
            console.error(`${file}: invalid UTF-8`);
            failures++;
            continue;
        }
        source.split(/\r?\n/).forEach((line, index) => {
            if (forbidden.some(sequence => line.includes(sequence))) {
                console.error(`${file}:${index + 1}: corrupt emoji sequence; save the intended characters as UTF-8`);
                failures++;
            }
        });
    }
    console.log(`AL encoding: ${files.length} files checked, ${failures} failures (${staged ? 'staged' : 'working tree'}).`);
    process.exitCode = failures ? 1 : 0;
} catch (error) {
    console.error(`AL encoding check failed: ${error.message}`);
    process.exitCode = 1;
}
