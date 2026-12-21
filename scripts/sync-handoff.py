#!/usr/bin/env python3
"""Export a private, resumable snapshot without production data or credentials."""
from pathlib import Path
import datetime, hashlib, json, os, shutil, subprocess, tempfile

root = Path(__file__).resolve().parents[1]
destination = Path.home() / 'Downloads' / 'Portico Project'
marker = 'portico-handoff-v1'
if destination.exists():
    state = destination / 'SYNC.json'
    if not state.exists() or json.loads(state.read_text()).get('format') != marker:
        raise SystemExit('Refusing to replace an unrecognized Downloads folder.')
staging = Path(tempfile.mkdtemp(prefix='.portico-handoff-', dir=destination.parent))
try:
    project = staging / 'project'; project.mkdir()
    for name in ['Sources', 'Tests', 'Resources', 'scripts', 'docs', '.github', '.githooks']:
        if (root/name).exists(): shutil.copytree(root/name, project/name, symlinks=True)
    for file in root.iterdir():
        if file.is_file() and (file.suffix in ['.md', '.swift'] or file.name in ['LICENSE', '.gitignore']):
            shutil.copy2(file, project/file.name)
    diagnostics = staging/'local-testing'; diagnostics.mkdir()
    source = root/'.qa/government'
    if source.exists():
        shutil.copytree(source, diagnostics/'government', symlinks=True,
                        ignore=shutil.ignore_patterns('itr-prefix', 'gst-prefix', 'itr-mounted', '__MACOSX'))
    for name in ['install-portico-update.py', 'ca-tests.log']:
        source = root/'.qa'/name
        if source.exists(): shutil.copy2(source, diagnostics/name)
    if (root/'dist/Portico.app').exists():
        shutil.copytree(root/'dist/Portico.app', staging/'build/Portico.app', symlinks=True)
    subprocess.run(['git', 'bundle', 'create', str(staging/'history.bundle'), '--all'], cwd=root, check=True, capture_output=True)
    head = subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()
    status = subprocess.check_output(['git','status','--short'],cwd=root,text=True)
    (staging/'LOCAL-CONTEXT.json').write_text(json.dumps({
        'canonical_workspace':str(root),'production_library':str(root/'.portico-data'),
        'installed_app':'/Applications/Portico.app','isolated_test_prefixes':str(root/'.qa/government'),
        'excluded':['production library and Tally licences/data','Wine runtime','test Wine prefixes (use canonical paths)','Swift build caches','unrelated local diagnostics'],
        'git_head':head,'working_tree_status':status
    },indent=2)+'\n')
    (staging/'START-HERE.md').write_text('''# Portico — new chat entry point

Read `project/AGENTS.md`, then `project/docs/HANDOFF.md`.
The latter contains current failures, exact tests, known limitations and next actions.

This is a private handoff snapshot. `project/` contains current source, including uncommitted changes. `history.bundle` contains committed Git history. `local-testing/` holds official installer downloads, extracted test payloads, scripts and logs. `build/` holds the locally built Portico when available. Do not publish this whole folder.

Prefer working in the canonical workspace from LOCAL-CONTEXT.json. To recover elsewhere: clone history.bundle into a new folder, then overlay project/ to retain the working snapshot. Do not copy this folder over a production app library. Test prefixes and Tally data are deliberately referenced rather than duplicated. No production backup is implied.

Update after every change using `python3 scripts/sync-handoff.py` from the canonical repo. See SYNC.json for last export time, Git HEAD and file hashes. The post-commit hook also exports automatically when enabled. Edits made outside this workflow are not watched automatically; new chats must follow AGENTS.md.
''')
    manifest={}
    for file in sorted(staging.rglob('*')):
        if file.is_symlink(): manifest[str(file.relative_to(staging))]={'symlink':os.readlink(file)}
        elif file.is_file():
            digest=hashlib.sha256()
            with file.open('rb') as stream:
                for chunk in iter(lambda:stream.read(1024*1024),b''):digest.update(chunk)
            manifest[str(file.relative_to(staging))]={'bytes':file.stat().st_size,'sha256':digest.hexdigest()}
    (staging/'SYNC.json').write_text(json.dumps({'format':marker,'updated_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'git_head':head,'files':manifest},indent=2)+'\n')
    previous=destination.with_name('Portico Project.previous')
    if previous.exists():
        state=previous/'SYNC.json'
        if not state.exists() or json.loads(state.read_text()).get('format')!=marker:raise RuntimeError('Unrecognized previous snapshot; refusing removal')
        shutil.rmtree(previous)
    if destination.exists():destination.rename(previous)
    try:staging.rename(destination)
    except BaseException:
        if previous.exists() and not destination.exists():previous.rename(destination)
        raise
    print(f'Updated {destination}: {len(manifest)} files; HEAD {head[:8]}')
finally:
    if staging.exists():shutil.rmtree(staging)
