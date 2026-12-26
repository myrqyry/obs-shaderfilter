#!/usr/bin/env python3
"""Static and native libobs Shaderfilter validation, without touching the running OBS UI."""
from pathlib import Path
import re
import shlex
import struct
import zlib
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
SHADER=ROOT/'data/myrqyry/wind-drift-events.shader'
SRC=ROOT/'obs-shaderfilter.c'
LICENSE=ROOT/'docs/shaders/wind-drift-events/LICENSE-MIT.txt'
NATIVE=ROOT/'tests/obs_wind_native_compile.c'


def check_contract(s: str):
    assert s.count('float4 mainImage(VertData v_in) : TARGET') == 1
    assert s.count('image.Sample(textureSampler,uv)') == 1
    assert re.search(r'for \(int i=0;i<(?:24|WIND_MAX_PARTICLES);i\+\+\)',s)
    assert 'int maximum=24;' in s
    assert 'elapsed_time_enable' in s and 'Wind_Mode==0' in s
    assert '#define USE_PM_ALPHA 1' not in s
    assert 'uniform bool Wind_OverlayOnly<' in s and '> = false;' in s
    assert 'texture2d image' not in s and 'technique Draw' not in s
    assert 'uniform texture2d ' not in s
    assert chr(92)+'n' not in s, 'Literal backslash-n escaped into shader source'
    assert 'float styleFall=' in s and 'float styleSpin=' in s
    assert 'elapsed_time_enable' in s and 'Wind_Mode==0' in s
    img=(ROOT/'docs/shaders/wind-drift-events/transparent-1920x1080.png').read_bytes()
    assert img[:8] == bytes((137,80,78,71,13,10,26,10))
    assert struct.unpack('>II',img[16:24])==(1920,1080)
    assert img[25] == 6, 'Expected 8-bit RGBA PNG'
    rgba=zlib.decompress(img[41:-16])
    assert len(rgba) == 1080*(1+1920*4)
    assert not any(rgba), 'Expected a truly transparent all-zero source'
    assert 'MIT License' in LICENSE.read_text()
    assert 'Copyright (c) 2026 Profesor Shader' in LICENSE.read_text()
    print('WIND_DRIFT_STATIC_CONTRACT_PASS=1')


def decode_template(source: str, name: str)->str:
    start=f'static const char *effect_template_{name} = "'
    assert source.count(start)==1, 'Shaderfilter template signature changed'
    body=source.split(start,1)[1].split('";',1)[0]
    return body.replace('\\\n','').replace('\\n','\n')


def main(source=SHADER):
    shader=source.read_text();check_contract(shader)
    src=SRC.read_text()
    combined=('#define OPENGL 1\n'+decode_template(src,'begin')+
              shader.replace('[loop]','')+'\n'+decode_template(src,'end'))
    assert combined.count('technique Draw')==1
    with tempfile.TemporaryDirectory(prefix='obs-wind-') as directory:
        t=Path(directory)
        effect=t/'wind-drift.effect';effect.write_text(combined)
        binary=t/'native-compile'
        flags=shlex.split(subprocess.check_output(['pkg-config','--cflags','--libs','libobs'],text=True))
        subprocess.run(['cc','-Wall','-Wextra','-O2',str(NATIVE),'-o',str(binary),*flags],check=True)
        result=subprocess.run([str(binary),str(effect)],text=True,capture_output=True)
        if result.returncode:
            raise RuntimeError(f'Native libobs error ({result.returncode}):\n{result.stdout}\n{result.stderr}')
        assert 'NATIVE_OBS_SHADER_COMPILE_PASS=1' in result.stdout
        print('WIND_DRIFT_NATIVE_OBS_PASS=1')
        probe=t/'pixels'
        include=subprocess.check_output(['pkg-config','--variable=includedir','libobs'],text=True).strip()
        libs=shlex.split(subprocess.check_output(['pkg-config','--libs','libobs'],text=True))
        subprocess.run(['g++','-std=c++17','-O2','-I'+str(Path(include)/'obs'),
                        str(ROOT/'tests/native_shader_pixel_probe.cpp'),'-o',str(probe),*libs],check=True)

        def readback(control, a, b, *settings):
            run=subprocess.run([str(probe),str(effect),control,str(a),str(b),*settings],
                               check=True,capture_output=True,text=True,timeout=30)
            assert not re.search(r'COMPILE_ERROR|Failed to create.*shader',run.stdout+run.stderr,re.I), run.stdout+run.stderr
            return run.stdout

        def with_defaults(control, settings):
            defaults={'Wind_Count':12,'Wind_Size':0.016,'Wind_Fall':0.55,'Wind_Direction':20,
                      'Wind_Force':0.30,'Wind_Gust':0.38,'Wind_Swirl':0.22,
                      'Wind_Tumble':0.70,'Wind_Duration':5,'Wind_Opacity':0.80,'Wind_Seed':21}
            overrides={s.split('=',1)[0] for s in settings}|{control}
            return [f'{k}={v}' for k,v in defaults.items() if k not in overrides]

        def overlay(control, a, b, *settings):
            explicit=with_defaults(control,settings)
            output=readback(control,a,b,'wind-overlay','Wind_OverlayOnly=1',*explicit,*settings)
            match=re.search(r'WIND_OVERLAY FIRST=(\d+) SECOND=(\d+) NON_PREMULT=(\d+) EQUAL=(\d+)',output)
            assert match, output
            n0,n1,bad,equal=map(int,match.groups())
            assert bad==0, (control,a,b,match.group())
            assert max(n0,n1)<128*96//4, ('unexpected fullscreen coverage',match.group())
            print(control,a,b,settings,match.group(),flush=True)
            return n0,n1,equal

        for style in range(8):
            settings=('Wind_Mode=0','Wind_Duration=1','Wind_Fall=0.10',f'Wind_Style={style}')
            n0,n1,_=overlay('elapsed_time_enable',0,0.30,*settings)
            assert n0==0 and n1>=8, ('burst onset',style,n0,n1)
            n0,n1,_=overlay('elapsed_time_enable',0.75,1.0,*settings)
            assert n0>=8 and n1==0, ('burst expiry',style,n0,n1)

        settings=('Wind_Mode=1','elapsed_time=3.2')
        n0,n1,equal=overlay('Wind_Duration',1,15,*settings)
        assert n0>=8 and n1==n0 and equal, ('continuous isolation',n0,n1,equal)
        for a,b in [(0,1),(1,2),(2,3),(3,4),(4,5),(5,6),(6,7),(0,7)]:
            n0,n1,equal=overlay('Wind_Style',a,b,*settings)
            assert n0>=8 and n1>=8 and not equal, ('shape',a,b,n0,n1,equal)
        n0,n1,equal=overlay('elapsed_time',3.2,3.6,'Wind_Mode=1')
        assert n0>=8 and n1>=8 and not equal, ('continuous motion',n0,n1,equal)
        assert 'WIND_TRANSPARENT_GPU_PASS=1' in readback(
            'Wind_Opacity',0,0,'wind-hidden-rgb','Wind_OverlayOnly=0','Wind_Mode=1')
        for linear in (0,1):
            assert 'WIND_PARTIAL_BYPASS_PASS=1' in readback(
                'Wind_Opacity',0,0,'wind-hidden-rgb','partial-alpha','Wind_OverlayOnly=0',f'Wind_LinearBlend={linear}')
        n0,n1,equal=overlay('elapsed_time',43200,43200.125,'Wind_Mode=1','Wind_Style=7')
        assert n0>=8 and n1>=8 and not equal, ('12-hour time sample',n0,n1,equal)
        for control in ('Wind_Defocus','Wind_Halo'):
            n0,n1,equal=overlay(control,0,1,'Wind_Mode=1','Wind_Style=5','elapsed_time=3.2')
            assert n0>=8 and n1>=8 and not equal, (control,n0,n1,equal)
            if control=='Wind_Halo':
                assert n1>n0, ('halo should extend coverage',n0,n1)
        settings=('Wind_Mode=1','Wind_Style=7','Wind_OverlayOnly=0','elapsed_time=3.2','Wind_Size=0.035')
        output=readback('Wind_LinearBlend',0,1,*with_defaults('Wind_LinearBlend',settings),*settings)
        match=re.search(r'CHANGED=(\d+) CHANGED_FROM_INPUT=\d+ ALPHA_CHANGED=(\d+)',output)
        assert match and int(match[1])>0 and int(match[2])==0, output
        print('WIND_DRIFT_PIXEL_PASS=1 timing, shapes, long-clock sample, optics, alpha')

if __name__=='__main__':main(Path(sys.argv[1]) if len(sys.argv)>1 else SHADER)
