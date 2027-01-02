#!/usr/bin/env python3
"""A scanner on the network that speaks eSCL, with pages in its feeder.
usage: scanner.py <port> <JPEG file>..."""
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

port, pages = int(sys.argv[1]), [open(name, 'rb').read() for name in sys.argv[2:]]
CAN = '''<?xml version="1.0"?><scan:ScannerCapabilities xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03" xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">
<pwg:MakeAndModel>Inkling 3</pwg:MakeAndModel><scan:Platen><scan:PlatenInputCaps><scan:MaxWidth>2550</scan:MaxWidth><scan:MaxHeight>3508</scan:MaxHeight>
<scan:ColorModes><scan:ColorMode>Grayscale8</scan:ColorMode><scan:ColorMode>RGB24</scan:ColorMode></scan:ColorModes>
<scan:ResolutionRange><scan:XResolutionRange><scan:Min>75</scan:Min><scan:Max>600</scan:Max></scan:XResolutionRange></scan:ResolutionRange>
</scan:PlatenInputCaps></scan:Platen></scan:ScannerCapabilities>'''


class Scanner(BaseHTTPRequestHandler):
    left = []
    def answer(self, code, kind='text/xml', body=b'', **more):
        self.send_response(code)
        for name, value in {'Content-Type': kind, 'Content-Length': len(body), **more}.items(): self.send_header(name, str(value))
        self.end_headers()
        self.wfile.write(body)
    def do_GET(self):
        if self.path == '/eSCL/ScannerCapabilities': self.answer(200, body=CAN.encode())
        elif self.path == '/eSCL/ScanJobs/1/NextDocument' and self.left: self.answer(200, 'image/jpeg', self.left.pop(0))
        else:
            self.answer(404)
            print('no more', self.path, flush=True)
    def do_POST(self):
        said = self.rfile.read(int(self.headers['Content-Length'])).decode()
        print('asked', said, flush=True)
        Scanner.left = list(pages)
        # By a name that only it knows.
        self.answer(201, Location='http://scanner.internal:%d/eSCL/ScanJobs/1' % port)
    def log_message(self, *_): pass


server = HTTPServer(('127.0.0.1', port), Scanner)
print('ready', flush=True)
server.serve_forever()
