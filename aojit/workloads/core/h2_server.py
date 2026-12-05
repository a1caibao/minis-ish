"""Local HTTP/2 server (python h2) for the libcurl / nghttp2 recording: TLS with ALPN h2, or h2c with
prior knowledge. usage: h2_server.py <port> <tls|plain>. Paths: /json, /blob/<n x 64 KB>, POST echo."""
import json, os, socket, ssl, sys, threading
import h2.config, h2.connection, h2.events
port, mode = int(sys.argv[1]), sys.argv[2]
chunk = os.urandom(65536)
JSON = json.dumps({'ok': True, 'items': list(range(500))}).encode()


def serve(sock):
    conn = h2.connection.H2Connection(config=h2.config.H2Configuration(client_side=False, header_encoding='utf-8'))
    conn.initiate_connection(); sock.sendall(conn.data_to_send())
    reqs, pending = {}, {}

    def flush():
        for sid in list(pending):
            data = pending[sid]
            while data:
                n = min(conn.local_flow_control_window(sid), conn.max_outbound_frame_size, len(data))
                if n <= 0:
                    break
                conn.send_data(sid, data[:n]); data = data[n:]
            if data:
                pending[sid] = data
            else:
                conn.end_stream(sid); del pending[sid]

    try:
        while True:
            d = sock.recv(65536)
            if not d:
                break
            for ev in conn.receive_data(d):
                if isinstance(ev, h2.events.RequestReceived):
                    reqs[ev.stream_id] = [dict(ev.headers), 0]
                elif isinstance(ev, h2.events.DataReceived):
                    reqs[ev.stream_id][1] += len(ev.data)
                    conn.acknowledge_received_data(ev.flow_controlled_length, ev.stream_id)
                elif isinstance(ev, h2.events.StreamEnded):
                    hdr, n = reqs.pop(ev.stream_id)
                    path = hdr.get(':path', '/')
                    if hdr.get(':method') in ('POST', 'PUT'):
                        body = json.dumps({'len': n}).encode()
                    elif path.startswith('/blob/'):
                        body = chunk * int(path.split('/')[2])
                    else:
                        body = JSON
                    conn.send_headers(ev.stream_id, [(':status', '200'), ('content-type', 'application/json'),
                                                     ('content-length', str(len(body)))])
                    pending[ev.stream_id] = body
                elif isinstance(ev, h2.events.ConnectionTerminated):
                    return
            flush()
            sock.sendall(conn.data_to_send())
    except (ConnectionError, ssl.SSLError, OSError):
        pass
    finally:
        sock.close()


ctx = None
if mode == 'tls':
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain('/tmp/aojit/net/ec.crt', '/tmp/aojit/net/ec.key')
    ctx.set_alpn_protocols(['h2'])
ls = socket.socket(); ls.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); ls.bind(('127.0.0.1', port)); ls.listen(32)
open(f'/tmp/aojit/net/server_{port}.ready', 'w').close()
while True:
    c, _ = ls.accept()
    if ctx:
        try:
            c = ctx.wrap_socket(c, server_side=True)
        except (ssl.SSLError, OSError):
            c.close(); continue
    threading.Thread(target=serve, args=(c,), daemon=True).start()
