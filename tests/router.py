"""Nachgebauter Router für den Test des Internetspiels: antwortet auf die UPnP-Suche, nimmt Freigaben an und leitet UDP weiter.
Aufruf: router.py [ablehnen|fremd]. Läuft nur auf 127.0.0.1. Port 47810 gilt als belegt, damit der Ausweichport geprüft wird."""
import http.server
import re
import socket
import struct
import sys
import threading
import time

WAY = sys.argv[1] if len(sys.argv) > 1 else ""
WEB = 49123
TYPE = "urn:schemas-upnp-org:service:WANIPConnection:1"
DESC = f"""<?xml version="1.0"?><root xmlns="urn:schemas-upnp-org:device-1-0"><specVersion><major>1</major><minor>0</minor></specVersion>
<URLBase>http://127.0.0.1:{WEB}</URLBase><device><deviceType>urn:schemas-upnp-org:device:InternetGatewayDevice:1</deviceType><friendlyName>Testrouter</friendlyName><UDN>uuid:1</UDN>
<deviceList><device><deviceType>urn:schemas-upnp-org:device:WANDevice:1</deviceType><UDN>uuid:2</UDN><serviceList><service><serviceType>urn:schemas-upnp-org:service:WANCommonInterfaceConfig:1</serviceType><serviceId>a</serviceId><controlURL>/c</controlURL><eventSubURL>/e</eventSubURL><SCPDURL>/s.xml</SCPDURL></service></serviceList>
<deviceList><device><deviceType>urn:schemas-upnp-org:device:WANConnectionDevice:1</deviceType><UDN>uuid:3</UDN>
<serviceList><service><serviceType>{TYPE}</serviceType><serviceId>b</serviceId><controlURL>/w</controlURL><eventSubURL>/e</eventSubURL><SCPDURL>/s.xml</SCPDURL></service></serviceList>
</device></deviceList></device></deviceList></device></root>"""


def relay(outer, inner):
    front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    front.bind(("127.0.0.1", outer))
    backs = {}
    while True:
        try:
            data, who = front.recvfrom(4096)
        except ConnectionResetError:
            continue
        if who not in backs:
            b = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            b.bind(("127.0.0.1", 0))
            backs[who] = b

            def back(b=b, who=who):
                while True:
                    try:
                        front.sendto(b.recvfrom(4096)[0], who)
                    except OSError:
                        time.sleep(0.01)
            threading.Thread(target=back, daemon=True).start()
        backs[who].sendto(data, ("127.0.0.1", inner))


class Web(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, body, code=200):
        body = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/xml")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        self.reply(DESC)

    def do_POST(self):
        text = self.rfile.read(int(self.headers["Content-Length"])).decode()
        what = self.headers["SOAPAction"].strip('"').split("#")[1]
        get = lambda k: (re.search(f"<{k}>(.*?)</{k}>", text) or [0, ""])[1]
        out, fail = "", 0
        if what == "GetStatusInfo":
            out = "<NewConnectionStatus>Connected</NewConnectionStatus><NewLastConnectionError>ERROR_NONE</NewLastConnectionError><NewUptime>99</NewUptime>"
        elif what == "GetExternalIPAddress":
            out = f"<NewExternalIPAddress>{'100.64.3.9' if WAY == 'fremd' else '1.2.3.4'}</NewExternalIPAddress>"
        elif what == "AddPortMapping":
            port, lease = int(get("NewExternalPort")), int(get("NewLeaseDuration") or 0)
            fail = 606 if WAY == "ablehnen" else 718 if port == 47810 else 725 if lease else 0
            print("FREIGABE", port, get("NewProtocol"), "auf", get("NewInternalClient"), get("NewInternalPort"), "Dauer", lease, "Fehler", fail, flush=True)
            if not fail:
                threading.Thread(target=relay, args=(port, int(get("NewInternalPort"))), daemon=True).start()
        elif what == "DeletePortMapping":
            print("ZURÜCKGENOMMEN", get("NewExternalPort"), get("NewProtocol"), flush=True)
        head = '<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
        if fail:
            self.reply(head + f'<s:Fault><faultcode>s:Client</faultcode><faultstring>UPnPError</faultstring><detail><UPnPError xmlns="urn:schemas-upnp-org:control-1-0"><errorCode>{fail}</errorCode><errorDescription>x</errorDescription></UPnPError></detail></s:Fault></s:Body></s:Envelope>', 500)
        else:
            self.reply(head + f'<u:{what}Response xmlns:u="{TYPE}">{out}</u:{what}Response></s:Body></s:Envelope>')


threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", WEB), Web).serve_forever, daemon=True).start()
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", 1900))
s.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, struct.pack("4s4s", socket.inet_aton("239.255.255.250"), socket.inet_aton("127.0.0.1")))
s.settimeout(0.5)
end = time.time() + 75
print("bereit", flush=True)
while time.time() < end:
    try:
        data, who = s.recvfrom(2048)
    except (socket.timeout, ConnectionResetError):
        continue
    if b"M-SEARCH" in data and b"InternetGatewayDevice" in data:
        s.sendto(f"HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=120\r\nST: urn:schemas-upnp-org:device:InternetGatewayDevice:1\r\nUSN: uuid:1\r\nEXT:\r\nSERVER: Test\r\nLOCATION: http://127.0.0.1:{WEB}/d.xml\r\n\r\n".encode(), who)
