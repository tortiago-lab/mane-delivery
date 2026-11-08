import { spawnSync } from 'node:child_process';
import { webBuildArgs } from './infinitepay-build-config.mjs';

const args = webBuildArgs();
process.stdout.write(`${args.at(-1)}\n`);
const executable = process.platform === 'win32' ? 'flutter.bat' : 'flutter';
const result = spawnSync(executable, args, {stdio: 'inherit', shell: process.platform === 'win32'});
if (result.error) throw result.error;
process.exit(result.status ?? 1);
