"""Verify Rivet output and substitute only the Rust stages in this CI checkout."""
from hashlib import sha256
import os
from pathlib import Path
import re


def prepare(root, digest, version):
    if not re.fullmatch(r'\d{4}\.\d\d\.\d\d\.\d{4}', version):
        raise ValueError('missing build version')
    native = root / 'native'
    if native.is_symlink() or sorted(p.name for p in native.iterdir()) != ['SHA256SUMS', 'amd64', 'arm64']:
        raise ValueError('unexpected payload')
    manifest = b''
    for arch, machine in [('amd64', 62), ('arm64', 183)]:
        binary = native / arch
        if binary.is_symlink() or not binary.is_file():
            raise ValueError('expected regular file')
        data = binary.read_bytes()
        if (data[:6] != b'\x7fELF\x02\x01' or int.from_bytes(data[18:20], 'little') != machine
                or version.encode() not in data):
            raise ValueError(f'wrong platform or version: {arch}')
        manifest += f'{sha256(data).hexdigest()}  {arch}\n'.encode()
    if sha256(manifest).hexdigest() != digest or (native / 'SHA256SUMS').read_bytes() != manifest:
        raise ValueError('release checksum mismatch')
    dockerfile = root / 'Dockerfile'
    text = dockerfile.read_text()
    start = text.index('# ---- deps ')
    end = text.index('# ---- runtime ', start)
    (native / 'data').mkdir()
    (native / 'data' / '.keep').touch()
    dockerfile.write_text(text[:start] + '''FROM scratch AS server
ARG TARGETARCH
COPY --chmod=0755 native/${TARGETARCH} /out/listaculous
COPY native/data/ /data/

''' + text[end:])
    print(f'Verified {version} amd64 + arm64: {digest}')


if __name__ == '__main__':
    prepare(Path.cwd(), os.environ['PAYLOAD'], os.environ['VERSION'])
