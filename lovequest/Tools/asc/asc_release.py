#!/usr/bin/env python3
"""Prepare and submit Hinova LoveQuest on App Store Connect through Apple's API.

Modes (first argument):
  plan    read only: print what is set up and what is missing
  apply   create or update the version, metadata, in-app purchases, prices, screenshots, review notes
  submit  send the prepared version (and its first in-app purchases) to App Review (manual release)

Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 in the environment and pyjwt + cryptography.
Run from the lovequest/ folder. Never prints secrets.
"""
import hashlib, json, os, re, sys, time, urllib.error, urllib.request
import jwt

BUNDLE = "Com.hinovaiq.lovequest"
BUILD_NUMBER = os.environ.get("BUILD_NUMBER", "32")
MODE = sys.argv[1] if len(sys.argv) > 1 else "plan"
WRITE = MODE in ("apply", "submit", "iaps", "resubmit", "pullback")
PREPARE_ONLY = MODE == "pullback"  # attach everything to a review draft but let the owner press Submit
META = json.load(open("Tools/asc/metadata.json"))
LOC = META["locale"]
TODO = []      # things only the person can do
PROBLEMS = []  # API calls that failed


def token():
    raw = os.environ["ASC_KEY_P8"].replace("\r", "")
    body = re.sub(r"\s+", "", re.sub(r"-----(BEGIN|END)[^-]*-----", "", raw))
    key = "-----BEGIN PRIVATE KEY-----\n" + "\n".join(body[i:i + 64] for i in range(0, len(body), 64)) + "\n-----END PRIVATE KEY-----\n"
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"})


TOKEN = token()
TOKEN_AT = time.time()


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


# ---------- app ----------
section("App")
s, j = get(f"/v1/apps?filter[bundleId]={BUNDLE}")
if s != 200 or not j.get("data"):
    print("App record not found"); sys.exit(1)
app = j["data"][0]
APP = app["id"]
print("   app:", app["attributes"].get("name"), "| content rights:", app["attributes"].get("contentRightsDeclaration"))
if app["attributes"].get("contentRightsDeclaration") != "DOES_NOT_USE_THIRD_PARTY_CONTENT":
    patch_if_different("content rights", app, {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"})

for url in (META["supportUrl"], META["privacyPolicyUrl"]):
    try:
        with urllib.request.urlopen(url, timeout=20) as r:
            print(f"   page {url}: {r.status}")
    except Exception as e:
        print(f"   ! page {url}: {e}")
        TODO.append(f"Support/privacy page not reachable: {url}")

# ---------- app info: name, subtitle, privacy URL, categories, age rating ----------
section("App info")
infos = get_all(f"/v1/apps/{APP}/appInfos")
editable = [i for i in infos if i["attributes"].get("appStoreState", i["attributes"].get("state")) not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")] or infos
info = editable[0]
print("   appInfo state:", info["attributes"].get("appStoreState"), info["attributes"].get("state"),
      "| age rating:", info["attributes"].get("appStoreAgeRating"))
for l in get_all(f"/v1/appInfos/{info['id']}/appInfoLocalizations"):
    if l["attributes"].get("locale") == LOC:
        patch_if_different("name/subtitle/privacy URL", l,
                           {"name": META["name"], "subtitle": META["subtitle"], "privacyPolicyUrl": META["privacyPolicyUrl"]})
s, cat = get(f"/v1/appInfos/{info['id']}?include=primaryCategory,secondaryCategory")
pc = (cat.get("data", {}).get("relationships", {}).get("primaryCategory", {}).get("data") or {}).get("id")
sc = (cat.get("data", {}).get("relationships", {}).get("secondaryCategory", {}).get("data") or {}).get("id")
print("   categories:", pc, sc)
if (pc, sc) != (META["primaryCategory"], META["secondaryCategory"]):
    print("   categories:", "updating" if WRITE else "would update")
    if WRITE:
        call("PATCH", f"/v1/appInfos/{info['id']}", {"data": {"type": "appInfos", "id": info["id"], "relationships": {
            "primaryCategory": rel("appCategories", META["primaryCategory"]),
            "secondaryCategory": rel("appCategories", META["secondaryCategory"])}}})

s, ar = get(f"/v1/appInfos/{info['id']}/ageRatingDeclaration")
if s == 200 and ar.get("data"):
    decl = ar["data"]
    print("   age rating answers now:", json.dumps(decl["attributes"], sort_keys=True))
    # Answers from Docs/launch/AGE_RATING_AND_REVIEW_NOTES.md: everything None/No except META["ageRating"].
    # Apple mixes yes/no and none/infrequent/frequent questions, so each answer is tried in both shapes.
    skip = ("kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride",
            "developerAgeRatingInfoUrl", "gracRatingClassificationNumber", "socialMediaAgeRestricted")
    BOOLS = {"gambling", "lootBox", "unrestrictedWebAccess", "advertising", "ageAssurance", "messagingAndChat",
             "parentalControls", "userGeneratedContent", "socialMedia", "sharedLocation", "healthOrWellnessTopics",
             "datingAndRelationships"}
    flip = set(json.loads(os.environ.get("AGE_FLIP", "[]")))  # attributes whose shape Apple rejected last time
    answers = {}
    for k in sorted(decl["attributes"]):
        if k in skip:
            continue
        want = META["ageRating"].get(k)
        is_bool = (k in BOOLS) != (k in flip)
        if want is None:
            answers[k] = False if is_bool else "NONE"
        elif want is True:
            answers[k] = True if is_bool else "INFREQUENT_OR_MILD"
        else:
            answers[k] = want
    if all(decl["attributes"].get(k) == v for k, v in answers.items()):
        print("   age rating answers: up to date")
    elif not WRITE:
        print("   age rating answers: would set", json.dumps(answers, sort_keys=True))
    else:
        for attempt in range(6):
            s2, j2 = call("PATCH", f"/v1/ageRatingDeclarations/{decl['id']}",
                          {"data": {"type": "ageRatingDeclarations", "id": decl["id"], "attributes": answers}}, quiet=True)
            if s2 == 200:
                print("   age rating answers: saved", json.dumps(answers, sort_keys=True))
                break
            errs = j2.get("errors", [])
            print("   ! age rating rejected:", json.dumps(errs)[:1500])
            bad = [e.get("source", {}).get("pointer", "").rsplit("/", 1)[-1] for e in errs]
            bad = [b for b in bad if b in answers]
            if not bad:
                PROBLEMS.append("age rating answers not accepted (see log)")
                break
            for b in bad:  # switch the rejected answers to the other shape and retry
                v = answers[b]
                answers[b] = ("NONE" if v is False else "INFREQUENT_OR_MILD" if v is True
                              else False if v == "NONE" else True)
    s2, ar2 = get(f"/v1/appInfos/{info['id']}")
    print("   age rating result:", (ar2.get("data") or {}).get("attributes", {}).get("appStoreAgeRating"))
else:
    TODO.append("Age rating questionnaire could not be read by the API")

# ---------- price (free) and availability ----------
section("App price and availability")
s, ps = get(f"/v1/apps/{APP}/appPriceSchedule?include=manualPrices,baseTerritory", quiet=True)
has_price = s == 200 and ps.get("data")
print("   price schedule:", "set" if has_price else f"not set ({s})")
if not has_price and WRITE:
    pts = get_all(f"/v1/apps/{APP}/appPricePoints?filter[territory]=USA&limit=200")
    free = next((p for p in pts if float(p["attributes"].get("customerPrice", "1")) == 0), None)
    print("   free price point:", free["id"] if free else f"not found among {len(pts)}")
    if free:
        call("POST", "/v1/appPriceSchedules", {
            "data": {"type": "appPriceSchedules", "relationships": {
                "app": rel("apps", APP), "baseTerritory": rel("territories", "USA"),
                "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
            "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None},
                          "relationships": {"appPricePoint": rel("appPricePoints", free["id"])}}]})
s, av = get(f"/v1/apps/{APP}/appAvailabilityV2", quiet=True)
has_av = s == 200 and av.get("data")
print("   availability:", "set" if has_av else f"not set ({s})")
territories = [t["id"] for t in get_all("/v1/territories?limit=200")]
if not has_av and WRITE:
    call("POST", "/v2/appAvailabilities", {
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                 "relationships": {"app": rel("apps", APP),
                                   "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": f"${{{t}}}"} for t in territories]}}},
        "included": [{"type": "territoryAvailabilities", "id": f"${{{t}}}", "attributes": {"available": True},
                      "relationships": {"territory": rel("territories", t)}} for t in territories]})


# ---------- uploads (screenshots) ----------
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


# ---------- in-app purchases ----------
section("In-app purchases")
existing = {i["attributes"]["productId"]: i for i in get_all(f"/v1/apps/{APP}/inAppPurchasesV2?limit=200")}
store_shot = os.environ.get("STORE_SCREENSHOT", "")
iap_ids = []
for want in META["iaps"]:
    pid = want["productId"]
    iap = existing.get(pid)
    if not iap:
        print(f"   {pid}: missing, {'creating' if WRITE else 'would create'} ({want['name']}, ${want['price']})")
        if not WRITE:
            continue
        s, j = call("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases", "attributes": {
            "name": want["referenceName"], "productId": pid, "inAppPurchaseType": "NON_CONSUMABLE",
            "familySharable": False, "reviewNote": "Unlocks extra cards. Open the Premium tab to buy or restore."},
            "relationships": {"app": rel("apps", APP)}}})
        if s not in (200, 201):
            continue
        iap = j["data"]
    iid = iap["id"]
    iap_ids.append((pid, iid))
    a = iap["attributes"]
    print(f"   {pid}: state {a.get('state')}, type {a.get('inAppPurchaseType')}, ref '{a.get('name')}'")
    # localization
    locs = get_all(f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations")
    loc = next((l for l in locs if l["attributes"].get("locale") == LOC), None)
    if loc:
        patch_if_different("  display name/description", loc, {"name": want["name"], "description": want["description"]})
    else:
        print("     localization: missing,", "creating" if WRITE else "would create")
        if WRITE:
            call("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
                 "attributes": {"locale": LOC, "name": want["name"], "description": want["description"]},
                 "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid)}}})
    # price
    # The price schedule shares the purchase's id.
    s, mp = get(f"/v1/inAppPurchasePriceSchedules/{iid}/manualPrices?include=inAppPurchasePricePoint,territory&limit=50", quiet=True)
    current = None
    if s == 200:
        current = [p["relationships"]["inAppPurchasePricePoint"]["data"]["id"] for p in mp.get("data", [])
                   if (p.get("relationships", {}).get("inAppPurchasePricePoint", {}).get("data"))]
        shown = [f"{x['attributes'].get('customerPrice')}" for x in mp.get("included", []) if x["type"] == "inAppPurchasePricePoints"]
        print(f"     price now: {', '.join(shown) or 'none'}")
    else:
        print(f"     price now: unknown ({s})")
    points = get_all(f"/v2/inAppPurchases/{iid}/pricePoints?filter[territory]=USA&limit=200")
    point = next((p for p in points if abs(float(p["attributes"].get("customerPrice", "-1")) - float(want["price"])) < 0.001), None)
    if not point:
        print(f"     ! no US price point for ${want['price']}")
    elif current and point["id"] in current:
        print(f"     price: ${want['price']} set")
    else:
        print(f"     price: {'setting' if WRITE else 'would set'} ${want['price']} (now {'set to another price' if current else 'not set'})")
        if WRITE:
            call("POST", "/v1/inAppPurchasePriceSchedules", {
                "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                    "inAppPurchase": rel("inAppPurchases", iid), "baseTerritory": rel("territories", "USA"),
                    "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p1}"}]}}},
                "included": [{"type": "inAppPurchasePrices", "id": "${p1}", "attributes": {"startDate": None},
                              "relationships": {"inAppPurchasePricePoint": rel("inAppPurchasePricePoints", point["id"])}}]})
    # availability
    s, iav = get(f"/v2/inAppPurchases/{iid}/inAppPurchaseAvailability", quiet=True)
    if s == 200 and iav.get("data"):
        print("     availability: set")
    else:
        print("     availability:", "setting all territories" if WRITE else "would set all territories")
        if WRITE:
            call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities",
                 "attributes": {"availableInNewTerritories": True},
                 "relationships": {"inAppPurchase": rel("inAppPurchases", iid),
                                   "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}})
    # review screenshot
    s, shot = get(f"/v2/inAppPurchases/{iid}/appStoreReviewScreenshot", quiet=True)
    if s == 200 and shot.get("data"):
        print("     review screenshot: present", shot["data"]["attributes"].get("assetDeliveryState", {}).get("state"))
    elif store_shot and os.path.exists(store_shot):
        print("     review screenshot:", "uploading" if WRITE else "would upload", os.path.basename(store_shot))
        if WRITE:
            upload_asset("inAppPurchaseAppStoreReviewScreenshots", "inAppPurchaseV2", "inAppPurchases", iid, store_shot)
    else:
        print("     review screenshot: missing (no store screenshot file given)")

# ---------- in-app purchases into review only ----------
if MODE == "iaps":
    section("Review submissions")
    for x in get_all(f"/v1/reviewSubmissions?filter[app]={APP}&filter[platform]=IOS"):
        print("   submission", x["id"][:8], x["attributes"].get("state"), x["attributes"].get("submittedDate"))
    section("Add in-app purchases to review")
    for pid, iid in iap_ids:
        s, j = call("POST", "/v1/inAppPurchaseSubmissions", {"data": {"type": "inAppPurchaseSubmissions",
                    "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid)}}}, quiet=True)
        print(f"   {pid}: {'submitted' if s in (200, 201) else str(s) + ' ' + json.dumps(j.get('errors', []))[:600]}")
        s, j = get(f"/v2/inAppPurchases/{iid}")
        print(f"     state now: {(j.get('data') or {}).get('attributes', {}).get('state')}")
    sys.exit(0)

# ---------- pull back a waiting review (resubmit mode) ----------
if MODE in ("resubmit", "pullback"):
    section("Pull back the waiting review")
    for x in get_all(f"/v1/reviewSubmissions?filter[app]={APP}&filter[platform]=IOS"):
        if x["attributes"].get("state") == "WAITING_FOR_REVIEW":
            s, _ = call("PATCH", f"/v1/reviewSubmissions/{x['id']}", {"data": {"type": "reviewSubmissions", "id": x["id"],
                        "attributes": {"canceled": True}}})
            print("   cancel requested:", s)
    for _ in range(24):
        vs = get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=50")
        states = [v["attributes"].get("appStoreState") for v in vs]
        print("   version state:", states)
        if any(st in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED") for st in states):
            break
        time.sleep(10)
    MODE = "submit"

# ---------- version ----------
section("App Store version")
versions = get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=50")
for v in versions:
    print("   version", v["attributes"].get("versionString"), v["attributes"].get("appStoreState") or v["attributes"].get("appVersionState"))
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
version = next((v for v in versions if (v["attributes"].get("appStoreState") in EDITABLE)), None)
IS_UPDATE = any(v["attributes"].get("versionString") != META["versionString"] for v in versions)
if not version and not any(v["attributes"].get("versionString") == META["versionString"] for v in versions):
    print("   no editable version,", "creating" if WRITE else "would create", META["versionString"])
    if WRITE:
        s, j = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {
            "platform": "IOS", "versionString": META["versionString"], "releaseType": META["releaseType"],
            "copyright": META["copyright"]}, "relationships": {"app": rel("apps", APP)}}})
        version = j.get("data") if s in (200, 201) else None
if version:
    VID = version["id"]
    patch_if_different("version settings", version, {"versionString": META["versionString"], "releaseType": META["releaseType"],
                                                       "copyright": META["copyright"]})
    # build
    builds = get_all(f"/v1/builds?filter[app]={APP}&filter[version]={BUILD_NUMBER}")
    build = builds[0] if builds else None
    s, vb = get(f"/v1/appStoreVersions/{VID}/build")
    attached = (vb.get("data") or {}).get("id") if s == 200 else None
    if not build:
        print(f"   ! build {BUILD_NUMBER} not found")
    else:
        ba = build["attributes"]
        print(f"   build {BUILD_NUMBER}: {ba.get('processingState')}, encryption answer {ba.get('usesNonExemptEncryption')}, attached: {attached == build['id']}")
        if ba.get("usesNonExemptEncryption") is None:
            patch_if_different("export compliance (no non-exempt encryption)", build, {"usesNonExemptEncryption": False})
        if attached != build["id"]:
            print("   attach build:", "yes" if WRITE else "would attach")
            if WRITE:
                call("PATCH", f"/v1/appStoreVersions/{VID}/relationships/build", rel("builds", build["id"]))
    # localization
    vlocs = get_all(f"/v1/appStoreVersions/{VID}/appStoreVersionLocalizations")
    vloc = next((l for l in vlocs if l["attributes"].get("locale") == LOC), None)
    wanted = {k: META[k] for k in ("description", "keywords", "promotionalText", "supportUrl", "marketingUrl")}
    if IS_UPDATE and META.get("whatsNew"):
        wanted["whatsNew"] = META["whatsNew"]
    if vloc:
        patch_if_different("description/keywords/URLs", vloc, wanted)
    else:
        print("   version localization missing,", "creating" if WRITE else "would create")
        if WRITE:
            s, j = call("POST", "/v1/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations",
                        "attributes": dict(wanted, locale=LOC), "relationships": {"appStoreVersion": rel("appStoreVersions", VID)}}})
            vloc = j.get("data")
    # screenshots
    if vloc:
        sets = {x["attributes"]["screenshotDisplayType"]: x for x in get_all(f"/v1/appStoreVersionLocalizations/{vloc['id']}/appScreenshotSets")}
        for display, folder in META["screenshots"].items():
            files = sorted(f for f in os.listdir(folder) if f.lower().endswith((".png", ".jpg", ".jpeg")))
            st = sets.get(display)
            have = get_all(f"/v1/appScreenshotSets/{st['id']}/appScreenshots") if st else []
            print(f"   screenshots {display}: {len(have)} uploaded, {len(files)} ready")
            if have or not WRITE:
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
    # Game Center is switched on per App Store version; remote play needs it on.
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
                gcv = j.get("data") if s == 200 else gcv
            s, gj = get(f"/v1/appStoreVersions/{VID}/gameCenterAppVersion", quiet=True)
            on = s == 200 and (gj.get("data") or {}).get("attributes", {}).get("enabled")
            print("   Game Center for this version now:", "ON" if on else "STILL OFF")
            if not on:
                PROBLEMS.append("Game Center not enabled for this version")
    # review details
    s, rd = get(f"/v1/appStoreVersions/{VID}/appStoreReviewDetail", quiet=True)
    detail = rd.get("data") if s == 200 else None
    wanted = {"notes": META["reviewNotes"], "demoAccountRequired": False}
    if detail:
        patch_if_different("review notes", detail, wanted)
        a = detail["attributes"]
        missing = [k for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail") if not a.get(k)]
        print("   review contact:", "complete" if not missing else "missing " + ", ".join(missing))
        if missing:
            TODO.append("App Review contact (first/last name, phone, email) on the version page")
    else:
        print("   review details: missing,", "creating notes" if WRITE else "would create notes")
        TODO.append("App Review contact (first/last name, phone, email) on the version page")
        if WRITE:
            call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": wanted,
                 "relationships": {"appStoreVersion": rel("appStoreVersions", VID)}}})

    # ---------- submit ----------
    if MODE == "submit":
        section("Submit for review")
        open_subs = [x for x in get_all(f"/v1/reviewSubmissions?filter[app]={APP}&filter[platform]=IOS")
                     if x["attributes"].get("state") in ("READY_FOR_REVIEW", "UNRESOLVED_ISSUES")]
        if open_subs:
            sub = open_subs[0]
        else:
            s, j = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                        "relationships": {"app": rel("apps", APP)}}})
            sub = j.get("data")
        if sub:
            items = get_all(f"/v1/reviewSubmissions/{sub['id']}/items")
            if not any((i.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}).get("id") == VID for i in items):
                call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                    "reviewSubmission": rel("reviewSubmissions", sub["id"]), "appStoreVersion": rel("appStoreVersions", VID)}}})
            all_iaps_in = True
            for pid, iid in iap_ids:
                if (existing.get(pid) or {}).get("attributes", {}).get("state") == "APPROVED":
                    print(f"   {pid}: already approved, nothing to submit")
                    continue
                s, j = call("POST", "/v1/inAppPurchaseSubmissions", {"data": {"type": "inAppPurchaseSubmissions",
                            "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid)}}}, quiet=True)
                ok = s in (200, 201)
                all_iaps_in &= ok
                print(f"   {pid}: {'added to the review' if ok else str(s) + ' ' + json.dumps(j.get('errors', []))[:500]}")
            if PREPARE_ONLY:
                print("   READY: version and purchases are in a review draft; the owner presses Submit for Review"
                      if all_iaps_in else "   version is editable again; add the purchases on the version page, then Submit")
            elif PROBLEMS and any("Game Center" in p for p in PROBLEMS):
                print("   ! not submitting: Game Center isn't on for this version")
            elif not all_iaps_in and os.environ.get("REQUIRE_IAPS", "1") == "1":
                print("   ! not submitting: the purchases could not be added (set REQUIRE_IAPS=0 to submit without them)")
                PROBLEMS.append("purchases not added; version left unsubmitted")
            else:
                s, j = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"],
                            "attributes": {"submitted": True}}})
                print("   SUBMITTED FOR REVIEW" if s == 200 else "   ! submission not accepted, see errors above")
else:
    print("   ! no editable version")

TODO.append("App Privacy: answer 'Data Not Collected' (App Store Connect › App Privacy) — not available in Apple's API")
TODO.append("Agreements: Paid Apps agreement, tax and banking active (needed for in-app purchases)")
section("Only the account owner can do")
for t in dict.fromkeys(TODO):
    print("   -", t)
section("API problems")
for p in PROBLEMS or ["none"]:
    print("   -", p)
