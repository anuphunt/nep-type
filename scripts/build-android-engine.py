#!/usr/bin/env python3
"""Build the shared Rust core for Android through the official NDK linker."""
import argparse,os,shutil,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
# ABI: (Rust target, NDK linker). armeabi-v7a is for phones whose Android is 32-bit.
TARGETS={'arm64-v8a':('aarch64-linux-android','aarch64-linux-android28-clang'),'armeabi-v7a':('armv7-linux-androideabi','armv7a-linux-androideabi28-clang'),'x86_64':('x86_64-linux-android','x86_64-linux-android28-clang')}
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--abi',choices=list(TARGETS),required=True);p.add_argument('--ndk',type=Path,required=True)
p.add_argument('--test-key',action='store_true',help='accept word updates signed with the test key; staged where only a debug build made with -Pneptype.wordsServer reads it')
args=p.parse_args()
triple,linker=TARGETS[args.abi]
prebuilt=list((args.ndk/'toolchains/llvm/prebuilt').glob('*/bin'))
if len(prebuilt)!=1 or not (prebuilt[0]/linker).exists():raise SystemExit('Android NDK toolchain not found')
env=os.environ.copy();env['PATH']=str(Path.home()/'.cargo/bin')+os.pathsep+env.get('PATH','');env['CARGO_TARGET_'+triple.upper().replace('-','_')+'_LINKER']=str(prebuilt[0]/linker)
subprocess.run(['python3',str(ROOT/'scripts/engine-data.py'),'check'],check=True)
subprocess.run(['rustup','target','add',triple],cwd=ROOT/'engine',env=env,check=True)
# The dictionary pack ships in the app's install-time asset pack, not inside the library.
# The test key gets a target folder of its own, so its library is never taken for the normal one.
target,features,staged=(ROOT/'engine/target/test-key','external-pack,checkout-pack','test-key-jni') if args.test_key else (ROOT/'engine/target','external-pack','shared-jni')
subprocess.run(['cargo','build','--locked','--release','--features',features,'--target',triple,'--target-dir',str(target)],cwd=ROOT/'engine',env=env,check=True)
out=ROOT/'platforms/android/app/build/generated'/staged/args.abi;out.mkdir(parents=True,exist_ok=True)
shutil.copyfile(target/triple/'release/libneptype_engine.so',out/'libNepTypeEngine.so')
print('Staged Rust engine (dictionary loaded from the asset pack):',out)
