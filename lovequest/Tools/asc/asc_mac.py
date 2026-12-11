#!/usr/bin/env python3
"""Prepare and submit the Mac version (macOS 1.0) of Hinova LoveQuest on App Store Connect.

Same app record as iOS (bundle Com.hinovaiq.lovequest, universal purchase), platform MAC_OS.
Never touches the iOS versions or their reviews.

Modes (first argument):
  plan    read only: what is set up for the Mac version and what is missing
  apply   create the macOS version, attach the Mac build, metadata, screenshots, Game Center, review notes
  submit  apply, then send the macOS version to App Review (owner's go-ahead only)

Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 and MAC_BUILD_NUMBER (optional: newest valid Mac build).
Run from the lovequest/ folder. Never prints secrets.
"""
import hashlib, json, os, re, sys, time, urllib.error, urllib.request
import jwt

BUNDLE = "Com.hinovaiq.lovequest"
PLATFORM = "MAC_OS"
MODE = sys.argv[1] if len(sys.argv) > 1 else "plan"
WRITE = MODE in ("apply", "submit")
META = json.load(open("Tools/asc/metadata.json"))
MAC = json.load(open("Tools/asc/metadata_mac.json"))
LOC = META["locale"]
BUILD_NUMBER = os.environ.get("MAC_BUILD_NUMBER", "").strip()
TODO, PROBLEMS = [], []


def token():
    raw = os.environ["ASC_KEY_P8"].replace("\r", "")
    body = re.sub(r"\s+", "", re.sub(r"-----(BEGIN|END)[^-]*-----", "", raw))
    key = "-----BEGIN PRIVATE KEY-----\n" + "\n".join(body[i:i + 64] for i in range(0, len(body), 64)) + "\n-----END PRIVATE KEY-----\n"
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})


TOKEN, TOKEN_AT = token(), time.time()


def call(method, path, body=None, quiet=False):
    global TOKEN, TOKEN_AT
    if time.time() - TOKEN_AT > 900:
        TOKEN, TOKEN_AT = token(), time.time()
    url = path if path.startswith("http") else "https://api.appstoreconnect.apple.com" + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Authorization": "Bearer " + TOKEN, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            j = json.loads(raw)
        except Exception:
            j = {"raw": raw[:500].decode(errors="replace")}
        if not quiet:
            errs = "; ".join(f"{x.get('code')}: {x.get('detail') or x.get('title')}" for x in j.get("errors", [])) or str(j)[:400]
            print(f"   ! {method} {path.split('?')[0]} -> {e.code} {errs}")
            if method != "GET":
                PROBLEMS.append(f"{method} {path.split('?')[0]}: {e.code} {errs}")
        return e.code, j


def get(path, quiet=False):
    return call("GET", path, quiet=quiet)


def get_all(path):
    out, nxt = [], path
    while nxt:
        s, j = get(nxt)
        if s != 200:
            break
        out += j.get("data", [])
        nxt = j.get("links", {}).get("next")
    return out


def rel(type_, id_):
    return {"data": {"type": type_, "id": id_}}


def section(title):
    print(f"\n== {title}")


def patch_if_different(kind, obj, wanted):
    attrs = obj.get("attributes", {})
    diff = {k: v for k, v in wanted.items() if attrs.get(k) != v}
    if not diff:
        print(f"   {kind}: up to date")
        return
    print(f"   {kind}: {'updating' if WRITE else 'would update'} {', '.join(diff)}")
    if WRITE:
        call("PATCH", f"/v1/{obj['type']}/{obj['id']}", {"data": {"type": obj["type"], "id": obj["id"], "attributes": diff}})


def upload_asset(create_type, rel_name, rel_type, rel_id, path):
    data = open(path, "rb").read()
    s, j = call("POST", f"/v1/{create_type}", {"data": {"type": create_type,
                "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
                "relationships": {rel_name: rel(rel_type, rel_id)}}})
    if s not in (200, 201):
        return False
    obj = j["data"]
    for op in obj["attributes"].get("uploadOperations") or []:
        chunk = data[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=chunk, method=op["method"],
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
        urllib.request.urlopen(req, timeout=120).read()
    s, _ = call("PATCH", f"/v1/{create_type}/{obj['id']}", {"data": {"type": create_type, "id": obj["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    return s == 200


# ---------- app ----------
section("App")
s, j = get(f"/v1/apps?filter[bundleId]={BUNDLE}")
if s != 200 or not j.get("data"):
    print("App record not found"); sys.exit(1)
APP = j["data"][0]["id"]
print("   app:", j["data"][0]["attributes"].get("name"))

ios_versions = get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=50")
print("   iOS versions (left alone):", [(v["attributes"]["versionString"], v["attributes"].get("appStoreState")) for v in ios_versions])

section("In-app purchases (shared with iOS through universal purchase)")
for i in get_all(f"/v1/apps/{APP}/inAppPurchasesV2?limit=200"):
    print(f"   {i['attributes']['productId']}: {i['attributes'].get('state')}")

# ---------- Mac builds ----------
section("Mac builds")
builds = get_all(f"/v1/builds?filter[app]={APP}&filter[preReleaseVersion.platform]={PLATFORM}&sort=-uploadedDate&limit=10"
                 "&fields[builds]=version,uploadedDate,processingState,expired,usesNonExemptEncryption")
for b in builds:
    a = b["attributes"]
    print(f"   build {a['version']}: {a['processingState']} uploaded {a['uploadedDate']} expired={a['expired']}")
build = None
if BUILD_NUMBER:
    build = next((b for b in builds if b["attributes"]["version"] == BUILD_NUMBER), None)
else:
    build = next((b for b in builds if b["attributes"]["processingState"] == "VALID" and not b["attributes"]["expired"]), None)
if not build:
    print(f"   ! no usable Mac build{' ' + BUILD_NUMBER if BUILD_NUMBER else ''} yet")
    PROBLEMS.append("no processed Mac build to attach")
elif build["attributes"]["processingState"] != "VALID":
    print(f"   ! build {build['attributes']['version']} is {build['attributes']['processingState']}, not ready")
    PROBLEMS.append("Mac build still processing or invalid")

# ---------- macOS version ----------
section("macOS App Store version")
versions = get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]={PLATFORM}&limit=50")
for v in versions:
    print("   version", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"))
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
version = next((v for v in versions if v["attributes"].get("appStoreState") in EDITABLE), None)
if not version and not versions:
    print("   no macOS version yet,", "creating" if WRITE else "would create", MAC["versionString"])
    if WRITE:
        s, j = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {
            "platform": PLATFORM, "versionString": MAC["versionString"], "releaseType": MAC["releaseType"],
            "copyright": META["copyright"]}, "relationships": {"app": rel("apps", APP)}}})
        version = j.get("data") if s in (200, 201) else None
if not version:
    print("   ! no editable macOS version" if versions or WRITE else "")
else:
    VID = version["id"]
    patch_if_different("version settings", version, {"versionString": MAC["versionString"], "releaseType": MAC["releaseType"],
                                                       "copyright": META["copyright"]})
    s, vb = get(f"/v1/appStoreVersions/{VID}/build", quiet=True)
    attached = (vb.get("data") or {}).get("id") if s == 200 else None
    if build:
        ba = build["attributes"]
        print(f"   build {ba['version']}: attached={attached == build['id']}, encryption answer {ba.get('usesNonExemptEncryption')}")
        if ba.get("usesNonExemptEncryption") is None and ba["processingState"] == "VALID":
            patch_if_different("export compliance (no non-exempt encryption)", build, {"usesNonExemptEncryption": False})
        if attached != build["id"] and ba["processingState"] == "VALID":
            print("   attach build:", "yes" if WRITE else "would attach")
            if WRITE:
                call("PATCH", f"/v1/appStoreVersions/{VID}/relationships/build", rel("builds", build["id"]))

    # localization
    vlocs = get_all(f"/v1/appStoreVersions/{VID}/appStoreVersionLocalizations")
    vloc = next((l for l in vlocs if l["attributes"].get("locale") == LOC), None)
    wanted = {"description": MAC["description"], "keywords": META["keywords"], "promotionalText": MAC["promotionalText"],
              "supportUrl": META["supportUrl"], "marketingUrl": META["marketingUrl"]}
    if vloc:
        patch_if_different("description/keywords/URLs", vloc, wanted)
    else:
        print("   localization missing,", "creating" if WRITE else "would create")
        if WRITE:
            s, j = call("POST", "/v1/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations",
                        "attributes": dict(wanted, locale=LOC), "relationships": {"appStoreVersion": rel("appStoreVersions", VID)}}})
            vloc = j.get("data")

    # screenshots
    if vloc:
        sets = {x["attributes"]["screenshotDisplayType"]: x for x in get_all(f"/v1/appStoreVersionLocalizations/{vloc['id']}/appScreenshotSets")}
        for display, folder in MAC["screenshots"].items():
            files = sorted(f for f in os.listdir(folder) if f.lower().endswith(".png")) if os.path.isdir(folder) else []
            st = sets.get(display)
            have = get_all(f"/v1/appScreenshotSets/{st['id']}/appScreenshots") if st else []
            print(f"   screenshots {display}: {len(have)} uploaded, {len(files)} ready")
            if not files and not have:
                PROBLEMS.append("no Mac screenshots in " + folder)
            if have or not WRITE or not files:
                continue
            if not st:
                s, j = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets",
                            "attributes": {"screenshotDisplayType": display},
                            "relationships": {"appStoreVersionLocalization": rel("appStoreVersionLocalizations", vloc["id"])}}})
                if s not in (200, 201):
                    continue
                st = j["data"]
            for f in files:
                ok = upload_asset("appScreenshots", "appScreenshotSet", "appScreenshotSets", st["id"], os.path.join(folder, f))
                print(f"     {f}: {'ok' if ok else 'failed'}")

    # Game Center is switched on per App Store version; remote play needs it.
    s, gj = get(f"/v1/appStoreVersions/{VID}/gameCenterAppVersion", quiet=True)
    gcv = gj.get("data") if s == 200 else None
    if gcv and gcv.get("attributes", {}).get("enabled"):
        print("   Game Center for this version: ON")
    else:
        print("   Game Center for this version:", "off" if gcv else f"not set up (HTTP {s})", "->", "turning on" if WRITE else "would turn on")
        if WRITE:
            if not gcv:
                s, j = call("POST", "/v1/gameCenterAppVersions", {"data": {"type": "gameCenterAppVersions",
                            "relationships": {"appStoreVersion": rel("appStoreVersions", VID)}}})
                gcv = j.get("data") if s in (200, 201) else None
            if gcv and not gcv.get("attributes", {}).get("enabled"):
                s, j = call("PATCH", f"/v1/gameCenterAppVersions/{gcv['id']}", {"data": {"type": "gameCenterAppVersions",
                            "id": gcv["id"], "attributes": {"enabled": True}}})
            s, gj = get(f"/v1/appStoreVersions/{VID}/gameCenterAppVersion", quiet=True)
            on = s == 200 and (gj.get("data") or {}).get("attributes", {}).get("enabled")
            print("   Game Center for this version now:", "ON" if on else "STILL OFF")
            if not on:
                PROBLEMS.append("Game Center not enabled for the macOS version")

    # review details: notes for the Mac, contact copied from the iOS version
    contact = {}
    for v in ios_versions:
        s, rd = get(f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail", quiet=True)
        a = (rd.get("data") or {}).get("attributes", {}) if s == 200 else {}
        if a.get("contactEmail"):
            contact = {k: a[k] for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail") if a.get(k)}
            break
    print("   review contact found on iOS version:", bool(contact))
    s, rd = get(f"/v1/appStoreVersions/{VID}/appStoreReviewDetail", quiet=True)
    detail = rd.get("data") if s == 200 else None
    wanted = dict(contact, notes=MAC["reviewNotes"], demoAccountRequired=False)
    if detail:
        patch_if_different("review notes and contact", detail, wanted)
    else:
        print("   review details missing,", "creating" if WRITE else "would create")
        if WRITE:
            call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": wanted,
                 "relationships": {"appStoreVersion": rel("appStoreVersions", VID)}}})
    if not contact:
        TODO.append("App Review contact on the macOS version page")

    # ---------- submit ----------
    if MODE == "submit":
        section("Submit the macOS version for review")
        s, vb = get(f"/v1/appStoreVersions/{VID}/build", quiet=True)
        if PROBLEMS or not (s == 200 and vb.get("data")):
            print("   ! not submitting, fix first:", PROBLEMS or ["no build attached"])
        else:
            open_subs = [x for x in get_all(f"/v1/reviewSubmissions?filter[app]={APP}&filter[platform]={PLATFORM}")
                         if x["attributes"].get("state") in ("READY_FOR_REVIEW", "UNRESOLVED_ISSUES")]
            if open_subs:
                sub = open_subs[0]
            else:
                s, j = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions",
                            "attributes": {"platform": PLATFORM}, "relationships": {"app": rel("apps", APP)}}})
                sub = j.get("data")
            if sub:
                items = get_all(f"/v1/reviewSubmissions/{sub['id']}/items")
                if not any((i.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}).get("id") == VID for i in items):
                    call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                        "reviewSubmission": rel("reviewSubmissions", sub["id"]), "appStoreVersion": rel("appStoreVersions", VID)}}})
                s, j = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"],
                            "attributes": {"submitted": True}}})
                print("   SUBMITTED FOR REVIEW" if s == 200 else "   ! submission not accepted, see errors above")
                time.sleep(5)
                s, vj = get(f"/v1/appStoreVersions/{VID}")
                print("   macOS version state now:", (vj.get("data") or {}).get("attributes", {}).get("appStoreState"))

section("Only the account owner can do")
for t in dict.fromkeys(TODO) or ["nothing"]:
    print("   -", t)
section("API problems")
for p in PROBLEMS or ["none"]:
    print("   -", p)
