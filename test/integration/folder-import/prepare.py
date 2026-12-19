"""Prepare the full test app with optional cross-app #362 tests, outside the checkout."""
import json
import pathlib
import re
import shutil
import sys

root = pathlib.Path(__file__).resolve().parents[3]
destination = pathlib.Path(sys.argv[1]).resolve()
if destination == root or root in destination.parents:
    raise SystemExit('Use a private build directory outside the checkout.')
shutil.copytree(root / 'test', destination, ignore=shutil.ignore_patterns('.alpackages', 'output', '*.app'), dirs_exist_ok=True)
manifest = json.loads((destination / 'app.json').read_text())
manifest['preprocessorSymbols'] = ['FOLDER_IMPORT_INTEGRATION']
manifest['dependencies'] += [
    {'id': '672df32a-a0c5-4a22-b591-0efa38023e95', 'name': 'Bifrost Attachments', 'publisher': 'Origo', 'version': '28.3.5.0'},
    {'id': '7cdb530b-b74b-446b-9ece-80e2b911bfb3', 'name': 'Bifrost Attachments - Tests', 'publisher': 'Origo', 'version': '28.3.5.0'}]
(destination / 'app.json').write_text(json.dumps(manifest, indent=2) + '\n')
# Restore optional source fragments only in the private integration project.
for relative in ['test/PlaybookImportChainori.Codeunit.al', 'src/Samples/EffectContractFixtureori.Codeunit.al']:
    source = destination / relative
    text = re.sub(
        r'^// folder-import-fragment: (.+)\n',
        lambda match: (root / 'test/integration/folder-import' / match[1]).read_text(),
        source.read_text(), flags=re.MULTILINE)
    source.write_text(text)
# Embed the shipped requests, so the acceptance tests cannot drift from the sample.
source = destination / 'test/PlaybookImportChainori.Codeunit.al'
text = source.read_text()
for number in [10, 20, 30, 40, 50]:
    request = json.loads((root / f'app/assets/playbooks/FOLDER-IMPORT/step{number}.json').read_text())
    literal = json.dumps(request, separators=(',', ':')).replace("'", "''")
    text = text.replace(f"'SAMPLE362_STEP{number}'", "'" + literal + "'")
source.write_text(text)
print(destination)
