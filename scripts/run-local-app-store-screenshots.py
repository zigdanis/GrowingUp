#!/usr/bin/env python3
"""Focused screenshot-only native capture, with all build evidence outside the checkout."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
INPUTS = ('GrowingUp', 'Core', 'Widget', 'GrowingUpUITests', 'GrowingUp.xcodeproj',
          'docs/app-store-demo-photos', 'marketing/fonts')

def run(args, log=None):
    if log:
        with log.open('w') as out:
            result = subprocess.run(args, cwd=ROOT, stdout=out, stderr=subprocess.STDOUT)
        if result.returncode:
            print(f'Failed ({result.returncode}): inspect {log}', flush=True)
            sys.exit(result.returncode)
    else:
        subprocess.run(args, cwd=ROOT, check=True)

def runtime_of(udid):
    """The simulator's runtime as the `27-1` form used in metadata."""
    devices = json.loads(subprocess.check_output(['xcrun', 'simctl', 'list', 'devices', '-j'], text=True))['devices']
    for runtime, entries in devices.items():
        if any(entry['udid'] == udid for entry in entries):
            return runtime.rsplit('iOS-', 1)[1]
    raise SystemExit(f'No simulator with UDID {udid}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--udid', required=True)
    parser.add_argument('--device', required=True)
    parser.add_argument('--family', required=True, choices=('dynamic-island', 'face-id', 'home-button', 'duo-outer', 'ipad-13'))
    parser.add_argument('--width', required=True, type=int)
    parser.add_argument('--height', required=True, type=int)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--derived-data', required=True, type=Path)
    args = parser.parse_args()
    xcode = subprocess.check_output(['xcodebuild', '-version'], text=True).split()[1]
    runtime = runtime_of(args.udid)
    output = args.output.resolve()
    if output == ROOT or ROOT in output.parents:
        parser.error('Capture evidence must be outside the repository')
    output.mkdir(parents=True, exist_ok=False)
    head = subprocess.check_output(['git','rev-parse','HEAD'], cwd=ROOT, text=True).strip()
    hashes = {}
    for folder in INPUTS:
        for path in sorted((ROOT / folder).rglob('*')):
            if path.is_file():
                hashes[str(path.relative_to(ROOT))] = hashlib.sha256(path.read_bytes()).hexdigest()
    metadata = {'workflow': 'local-screenshot-only', 'head_sha':head,
                'run_id':output.name, 'device':args.device,
                'simulator_udid':args.udid, 'family':args.family, 'runtime':runtime,
                'xcode':xcode, 'native_width':args.width, 'native_height':args.height,
                'capture_input_hashes':hashes}
    (output / 'metadata.json').write_text(json.dumps(metadata,indent=2)+'\n')
    base=['xcodebuild','-project','GrowingUp.xcodeproj','-scheme','GrowingUpUI',
          '-derivedDataPath',str(args.derived_data.resolve()),'-destination',f'id={args.udid}',
          '-parallel-testing-enabled','NO','-collect-test-diagnostics','never',
          '-only-testing:GrowingUpUITests/AppStoreScreenshotTests/testCaptureAppStoreScreenshots',
          'GROWINGUP_APP_STORE_CAPTURE=1',f'GROWINGUP_APP_STORE_PHOTOS={ROOT}/docs/app-store-demo-photos',
          'CODE_SIGNING_ALLOWED=NO']
    for locale in ('en','ru'):
        folder=output / locale; folder.mkdir()
        (folder/'metadata.json').write_text(json.dumps(metadata | {'locale':locale},indent=2)+'\n')
        print(f'{args.device}: {locale} build-for-testing; {folder}',flush=True)
        run(base[:1]+['build-for-testing']+base[1:]+[f'GROWINGUP_APP_STORE_LOCALE={locale}'],folder/'build.log')
        print(f'{args.device}: {locale} capture started',flush=True)
        test = base[:1]+['test-without-building']+base[1:]+[f'GROWINGUP_APP_STORE_LOCALE={locale}']
        run(test+['-resultBundlePath',str(folder/'UI.xcresult')],folder/'xcodebuild.log')
        run(['xcrun','xcresulttool','export','attachments','--path',str(folder/'UI.xcresult'),
             '--output-path',str(folder/'attachments')])
        for kind in ('summary','tests'):
            data=subprocess.check_output(['xcrun','xcresulttool','get','test-results',kind,
                                           '--path',str(folder/'UI.xcresult')])
            (folder/('test-summary.json' if kind=='summary' else 'tests.json')).write_bytes(data)
        print(f'{args.device}: {locale} native capture exported',flush=True)
    print(f'Completed screenshot-only capture: {output}',flush=True)

if __name__ == '__main__':
    main()
