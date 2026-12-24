import http.server, sys, urllib.parse, datetime
PORT = 8123
def fold(line):
    out=[]; b=line
    while len(b.encode())>75:
        cut=75 if not out else 74
        out.append(b[:cut]); b=b[cut:]
    out.append(b); return "\r\n ".join(out)
def ics(way, seq, hour):
    url="http://localhost:8123/page.html#r=eyJ2IjoxfQ-"+"abcdefghij"*29+"-END"
    l=["BEGIN:VCALENDAR","VERSION:2.0","PRODID:-//try//shot//EN","CALSCALE:GREGORIAN",
       "BEGIN:VEVENT","UID:weekly-%s@try.example"%way,"DTSTAMP:20261224T100000Z","SEQUENCE:%d"%seq,"DTSTART:20261231T%02d0000"%hour,"DURATION:PT15M","RRULE:FREQ=WEEKLY","SUMMARY:Shot day "+way,"URL:"+url,"DESCRIPTION:"+url,
       "BEGIN:VALARM","ACTION:DISPLAY","DESCRIPTION:Shot day","TRIGGER:PT0M","END:VALARM","END:VEVENT",
       "BEGIN:VEVENT","UID:supply-%s@try.example"%way,"DTSTAMP:20261224T100000Z","SEQUENCE:%d"%seq,"DTSTART:20270114T%02d0000"%hour,"DURATION:PT15M","SUMMARY:Order the next supply "+way,"END:VEVENT","END:VCALENDAR"]
    return "".join(fold(x)+"\r\n" for x in l)
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, f, *a):
        with open("/tmp/out/server.log","a") as o: o.write("%s %s | UA=%s\n"%(datetime.datetime.utcnow().strftime("%H:%M:%S"), f%a, self.headers.get("User-Agent","")))
    def do_GET(self):
        u=urllib.parse.urlparse(self.path); q=dict(urllib.parse.parse_qsl(u.query))
        if u.path=="/real.ics":
            b=ics("F",int(q.get("seq",0)),int(q.get("hour",9))).encode()
            self.send_response(200); self.send_header("Content-Type","text/calendar; charset=utf-8"); self.send_header("Content-Length",str(len(b))); self.end_headers(); self.wfile.write(b); return
        super().do_GET()
    def end_headers(self):
        self.send_header("Cache-Control","no-store"); super().end_headers()
import functools, os
http.server.ThreadingHTTPServer(("",PORT), functools.partial(H, directory=os.path.dirname(os.path.abspath(__file__)))).serve_forever()
