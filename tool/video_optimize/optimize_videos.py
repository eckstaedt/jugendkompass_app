#!/usr/bin/env python3
"""Videos streamingfähig machen (Pipeline-Task TASK=video-optimize).

Die Originale sind 100–450 MB groß und haben das Inhaltsverzeichnis (moov) am Ende.
Über das Gateway dauert jede Teilanfrage dann ~1 s und lange Verbindungen brechen nach
~30 s ab: auf dem iPhone laden Videos nicht. Dieses Skript lädt jedes Video stückweise
herunter, kodiert es als H.264/AAC (lange Seite max. MAX_SIDE, moov vorne) und lädt es
als videos/optimized/<id>-<hash>.mp4 per TUS (6-MB-Stücke) hoch. Danach zeigen
videos.url und video_subtitles.video_url auf die neue Datei. Originale bleiben liegen.

Umgebung: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, optional MAX_SIDE (1280), CRF (24),
ONLY_IDS (Komma-Liste), DRY=1 (nur anzeigen), SHARD/SHARDS (parallel).
"""
import base64, hashlib, json, os, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request

SB = os.environ["SUPABASE_URL"].rstrip("/")
KEY = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
H = {"apikey": KEY, "Authorization": f"Bearer {KEY}"}
MAX_SIDE = int(os.environ.get("MAX_SIDE", "1280"))
CRF = os.environ.get("CRF", "24")
DRY = os.environ.get("DRY") == "1"
ONLY = {x.strip() for x in os.environ.get("ONLY_IDS", "").split(",") if x.strip()}
SHARD, SHARDS = int(os.environ.get("SHARD", "0")), int(os.environ.get("SHARDS", "1"))
CHUNK_DL = 24 * 1024 * 1024
CHUNK_UP = 6 * 1024 * 1024  # Supabase-TUS verlangt genau 6 MB je Stück
PREFIX = "/storage/v1/object/public/videos/"


def req(method, url, body=None, headers=None, timeout=120):
    r = urllib.request.Request(url, data=body, method=method, headers={**H, **(headers or {})})
    return urllib.request.urlopen(r, timeout=timeout)


def rest(method, path, body=None, extra=None):
    data = json.dumps(body).encode() if body is not None else None
    with req(method, SB + path, data, {"Content-Type": "application/json", **(extra or {})}) as res:
        t = res.read().decode()
        return json.loads(t) if t else None


def retry(fn, what, tries=6):
    for i in range(tries):
        try:
            return fn()
        except Exception as e:  # noqa: BLE001
            if i == tries - 1:
                raise
            print(f"  {what}: {e} – neuer Versuch", flush=True)
            time.sleep(3 * (i + 1))


def download(url, dst):
    """Stückweise per Range, weil das Gateway lange Verbindungen nach ~30 s kappt."""
    safe = urllib.parse.quote(url, safe=":/?&=%")
    with req("HEAD", safe) as r:
        size = int(r.headers["Content-Length"])
    with open(dst, "wb") as f:
        pos = 0
        while pos < size:
            end = min(pos + CHUNK_DL, size) - 1

            def get():
                with req("GET", safe, headers={"Range": f"bytes={pos}-{end}"}, timeout=90) as r:
                    data = r.read()
                if len(data) != end - pos + 1:
                    raise IOError(f"{len(data)} statt {end - pos + 1} Bytes")
                return data

            f.write(retry(get, f"Download {pos}"))
            pos = end + 1
    return size


def probe(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration:stream=codec_type,width,height",
                          "-of", "json", path], capture_output=True, text=True, check=True).stdout
    j = json.loads(out)
    v = next((s for s in j.get("streams", []) if s.get("codec_type") == "video"), {})
    a = any(s.get("codec_type") == "audio" for s in j.get("streams", []))
    return float(j["format"].get("duration") or 0), v.get("width", 0), v.get("height", 0), a


def encode(src, dst):
    _, w, h, has_audio = probe(src)
    # lange Seite auf MAX_SIDE begrenzen (hoch- wie querformat), gerade Maße
    vf = (f"scale='if(gte(iw,ih),min({MAX_SIDE},iw),-2)':'if(gte(iw,ih),-2,min({MAX_SIDE},ih))',"
          "format=yuv420p")
    cmd = ["ffmpeg", "-y", "-v", "error", "-i", src, "-map", "0:v:0", "-c:v", "libx264", "-preset", "veryfast",
           "-crf", CRF, "-maxrate", "4M", "-bufsize", "8M", "-profile:v", "high", "-vf", vf]
    if has_audio:
        cmd += ["-map", "0:a:0", "-c:a", "aac", "-b:a", "128k", "-ac", "2"]
    cmd += ["-movflags", "+faststart", dst]
    subprocess.run(cmd, check=True)
    print(f"  {w}x{h} → {os.path.getsize(dst) / 1e6:.1f} MB", flush=True)


def b64(s):
    return base64.b64encode(s.encode()).decode()


def upload(path, obj):
    size = os.path.getsize(path)
    meta = ",".join([f"bucketName {b64('videos')}", f"objectName {b64(obj)}",
                     f"contentType {b64('video/mp4')}", f"cacheControl {b64('604800')}"])
    tus = {"Tus-Resumable": "1.0.0"}
    with req("POST", SB + "/storage/v1/upload/resumable",
             headers={**tus, "Upload-Length": str(size), "Upload-Metadata": meta, "x-upsert": "true"}) as r:
        loc = r.headers["Location"]
    # Location kann eine interne Adresse sein: nur den Pfad übernehmen
    p = urllib.parse.urlparse(loc).path
    loc = SB + p[p.index("/storage/v1/"):] if "/storage/v1/" in p else SB + "/storage/v1" + p
    with open(path, "rb") as f:
        off = 0
        while off < size:
            f.seek(off)
            data = f.read(CHUNK_UP)

            def patch():
                with req("PATCH", loc, data, {**tus, "Upload-Offset": str(off),
                                              "Content-Type": "application/offset+octet-stream"}, timeout=90) as r:
                    return int(r.headers["Upload-Offset"])

            try:
                off = retry(patch, f"Upload {off}")
            except urllib.error.HTTPError as e:
                if e.code != 409:
                    raise
                with req("HEAD", loc, headers=tus) as r:  # Offset abgleichen
                    off = int(r.headers["Upload-Offset"])


def main():
    videos = rest("GET", "/rest/v1/videos?select=id,url,title&order=created_at.desc")
    todo = [v for v in videos if v.get("url") and "/videos/optimized/" not in v["url"]
            and v["url"].startswith(SB + PREFIX) and (not ONLY or str(v["id"]) in ONLY)]
    todo = [v for i, v in enumerate(todo) if i % SHARDS == SHARD]
    print(f"{len(todo)} Videos zu bearbeiten (Teil {SHARD + 1}/{SHARDS})", flush=True)
    failed = 0
    for v in todo:
        print(f"[{v['id']}] {v['title']}", flush=True)
        if DRY:
            continue
        try:
            with tempfile.TemporaryDirectory() as d:
                src, dst = os.path.join(d, "src"), os.path.join(d, "out.mp4")
                size = download(v["url"], src)
                print(f"  geladen {size / 1e6:.1f} MB", flush=True)
                encode(src, dst)
                os.remove(src)
                h = hashlib.sha1(open(dst, "rb").read(1 << 20)).hexdigest()[:8]
                obj = f"optimized/{v['id']}-{h}.mp4"
                upload(dst, obj)
                new = SB + PREFIX + obj
                # Kontrolle: neue Datei muss abrufbar sein, bevor der Link umgestellt wird
                with req("GET", new, headers={"Range": "bytes=0-1"}) as r:
                    assert r.status in (200, 206), r.status
                old = v["url"]
                rest("PATCH", f"/rest/v1/videos?id=eq.{v['id']}", {"url": new}, {"Prefer": "return=minimal"})
                rest("PATCH", "/rest/v1/video_subtitles?video_url=eq." + urllib.parse.quote(old, safe=""),
                     {"video_url": new}, {"Prefer": "return=minimal"})
                print(f"  umgestellt: {new}", flush=True)
        except Exception as e:  # noqa: BLE001
            failed += 1
            print(f"  FEHLER: {e}", flush=True)
    if failed:
        print(f"{failed} Videos fehlgeschlagen", flush=True)
        sys.exit(1)


if __name__ == "__main__":
    main()
