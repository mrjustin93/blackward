#!/usr/bin/env python3
"""Serve one Blackward mobile export, with optional precompressed game files.

Usage: python tools/serve-mobile.py [--port 8876] [--bind 127.0.0.1]
This does not edit the tunnel, publish files, or start other services.
"""

from __future__ import annotations

import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit


def accepts_gzip(value: str) -> bool:
    """Honor explicit gzip q=0, including when a wildcard is also present."""
    qualities: dict[str, float] = {}
    for entry in value.lower().split(','):
        fields = [part.strip() for part in entry.split(';')]
        if not fields[0]:
            continue
        quality = 1.0
        for parameter in fields[1:]:
            if parameter.startswith('q='):
                try:
                    quality = float(parameter[2:])
                except ValueError:
                    quality = 0.0
        qualities[fields[0]] = quality
    return qualities.get('gzip', qualities.get('*', 0.0)) > 0


class MobileHandler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        '.wasm': 'application/wasm',
        '.pck': 'application/octet-stream',
        '.js': 'application/javascript',
    }

    def send_head(self):
        root = Path(self.directory).resolve()
        requested = Path(self.translate_path(self.path)).resolve()
        if not requested.is_relative_to(root):
            self.send_error(403, 'Outside export directory')
            return None
        if requested.is_dir():
            parts = urlsplit(self.path)
            if not parts.path.endswith('/'):
                self.send_response(301)
                self.send_header('Location', urlunsplit(('', '', parts.path+'/', parts.query, '')))
                self.send_header('Content-Length', '0')
                self.end_headers()
                return None
            requested = (requested/'index.html').resolve()
            if not requested.is_relative_to(root):
                self.send_error(403, 'Outside export directory')
                return None
        if not requested.is_file():
            self.send_error(404, 'Export file not found')
            return None

        use_gzip = False
        served = requested
        compressible = requested.suffix.lower() in {'.wasm', '.pck'}
        if compressible and accepts_gzip(self.headers.get('Accept-Encoding', '')):
            compressed = requested.with_name(requested.name+'.gz')
            if compressed.is_file() and compressed.resolve().is_relative_to(root):
                if compressed.stat().st_mtime >= requested.stat().st_mtime:
                    served = compressed
                    use_gzip = True
        try:
            stream = served.open('rb')
        except OSError:
            self.send_error(404, 'Export file unavailable')
            return None

        self.send_response(200)
        self.send_header('Content-Type', self.guess_type(str(requested)))
        self.send_header('Content-Length', str(served.stat().st_size))
        self.send_header('Last-Modified', self.date_time_string(requested.stat().st_mtime))
        # Fixed filenames are intentional during iterative phone playtesting.
        self.send_header('Cache-Control', 'no-cache')
        self.send_header('X-Content-Type-Options', 'nosniff')
        if compressible:
            self.send_header('Vary', 'Accept-Encoding')
        if use_gzip:
            self.send_header('Content-Encoding', 'gzip')
        self.end_headers()
        return stream


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--bind', default='127.0.0.1')
    parser.add_argument('--port', type=int, default=8876)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1]/'build'/'mobile')
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error('--port must be between 1 and 65535')
    export_root = args.root.resolve()
    if not (export_root/'index.html').is_file():
        parser.error(f'No index.html in {export_root}. Run Build-Mobile.ps1 first.')
    handler = partial(MobileHandler, directory=str(export_root))
    with ThreadingHTTPServer((args.bind, args.port), handler) as server:
        print(f'Blackward mobile: http://{args.bind}:{args.port}/', flush=True)
        print(f'Export directory: {export_root}', flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == '__main__':
    main()
