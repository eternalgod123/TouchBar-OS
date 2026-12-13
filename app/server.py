#!/usr/bin/env python3
# MTMR Studio 本地后端：应用目录 / Dock 常驻应用读写 / 触感开关 / 重启 MTMR
import argparse, base64, copy, ctypes, json, os, signal, subprocess, plistlib, hashlib, time, urllib.error, urllib.request
from http.server import HTTPServer, SimpleHTTPRequestHandler
from pathlib import Path
from urllib.parse import urlparse, parse_qs

ROOT = Path(__file__).parent.resolve()
DOMAIN = os.environ.get("MTMR_STUDIO_DEFAULTS_DOMAIN", "com.toxblh.mtmr")
PERSIST_KEY = "com.toxblh.mtmr.dock.persistent"
HAPTIC_KEY = "com.toxblh.mtmr.settings.hapticFeedback"
STRENGTH_KEY = "com.toxblh.mtmr.settings.hapticStrength"
HAPTIC_RELEASE_KEY = "com.toxblh.mtmr.settings.hapticRelease"
HAPTIC_WAVEFORM_KEY = "com.toxblh.mtmr.settings.hapticWaveform"
HAPTIC_CUSTOM_P1_KEY = "com.toxblh.mtmr.settings.hapticCustomPrimaryID"
HAPTIC_CUSTOM_P2_KEY = "com.toxblh.mtmr.settings.hapticCustomSecondaryID"
HAPTIC_CUSTOM_DELAY_KEY = "com.toxblh.mtmr.settings.hapticCustomDelayMs"
VALID_WAVEFORMS = {"standard", "mechanical", "overclocked", "dial", "custom"}
SOUND_KEY = "com.toxblh.mtmr.settings.clickSound"
SOUND_NAME_KEY = "com.toxblh.mtmr.settings.clickSoundName"
SOUND_VOLUME_KEY = "com.toxblh.mtmr.settings.clickSoundVolume"
SOUND_NAMES = ["Tink", "Pop", "Purr", "Glass", "Ping", "Submarine"]
ICON_CACHE = Path("/tmp/mtmr-studio-icons")
ICON_CACHE.mkdir(exist_ok=True)

APP_DIRS = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
            os.path.expanduser("~/Applications")]

def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


ENGINE_PROCESS = None


def exact_process_ids(executable):
    """Match only the embedded engine's full command, never another MTMR installation."""
    result = subprocess.run(["ps", "-axo", "pid=,command="], capture_output=True, text=True)
    identifiers = []
    for line in result.stdout.splitlines():
        parts = line.strip().split(None, 1)
        if len(parts) == 2 and parts[1] == executable:
            identifiers.append(int(parts[0]))
    return identifiers


def restart_integrated_engine(engine):
    global ENGINE_PROCESS
    if not engine:
        raise RuntimeError("未配置内嵌 MTMR 引擎路径，已停止自动重启。")
    executable = engine
    if os.path.isdir(engine):
        with open(os.path.join(engine, "Contents", "Info.plist"), "rb") as file:
            name = plistlib.load(file)["CFBundleExecutable"]
        executable = os.path.join(engine, "Contents", "MacOS", name)
    if not os.path.isfile(executable) or not os.access(executable, os.X_OK):
        raise RuntimeError("内嵌 MTMR 可执行文件不存在或不可执行：" + executable)
    if ENGINE_PROCESS is not None:
        ENGINE_PROCESS.poll()
    previous = set(exact_process_ids(executable))
    for pid in previous:
        try:
            os.kill(pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        if ENGINE_PROCESS is not None:
            ENGINE_PROCESS.poll()
        if not previous.intersection(exact_process_ids(executable)):
            break
        time.sleep(0.1)
    survivors = previous.intersection(exact_process_ids(executable))
    if survivors:
        raise RuntimeError("旧 MTMR 引擎未退出：" + ", ".join(map(str, sorted(survivors))))
    # LaunchServices may defer `open` for many seconds. Starting the embedded executable directly
    # gives us an actual child PID and a reliable success/failure result without touching stable MTMR.
    ENGINE_PROCESS = subprocess.Popen([executable])
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        current = exact_process_ids(executable)
        if current == [ENGINE_PROCESS.pid]:
            print(f"MTMR engine restarted: {sorted(previous)} -> {current}", flush=True)
            return
        if ENGINE_PROCESS.poll() is not None:
            raise RuntimeError("新 MTMR 引擎启动后立即退出：" + str(ENGINE_PROCESS.returncode))
        time.sleep(0.05)
    raise RuntimeError("新 MTMR 引擎未通过进程确认：" + str(exact_process_ids(executable)))


def app_info(app_path):
    plist_path = Path(app_path) / "Contents/Info.plist"
    if not plist_path.exists():
        return None
    try:
        with open(plist_path, "rb") as f:
            pl = plistlib.load(f)
    except Exception:
        return None
    bundle_id = pl.get("CFBundleIdentifier")
    if not bundle_id:
        return None
    name = pl.get("CFBundleDisplayName") or pl.get("CFBundleName") or Path(app_path).stem
    # 图标
    icon = pl.get("CFBundleIconFile") or pl.get("CFBundleIconName") or "AppIcon"
    if not icon.endswith(".icns"):
        icon += ".icns"
    icon_path = Path(app_path) / "Contents/Resources" / icon
    return {"name": name, "bundleId": bundle_id, "path": app_path,
            "iconPath": str(icon_path) if icon_path.exists() else None}

_catalog = None
def catalog():
    global _catalog
    if _catalog is not None:
        return _catalog
    apps = {}
    for d in APP_DIRS:
        if not os.path.isdir(d):
            continue
        for entry in sorted(os.listdir(d)):
            if entry.endswith(".app"):
                info = app_info(os.path.join(d, entry))
                if info:
                    apps[info["bundleId"]] = info
    _catalog = sorted(apps.values(), key=lambda a: a["name"].lower())
    return _catalog

SUPPORT_DIRECTORY = os.environ.get("MTMR_STUDIO_SUPPORT_DIRECTORY", "")
if not SUPPORT_DIRECTORY:
    studio_support = os.path.expanduser("~/Library/Application Support/MTMR Studio Activities")
    SUPPORT_DIRECTORY = studio_support if os.path.exists(
        os.path.join(studio_support, "capsule-state.json")
    ) else os.path.expanduser("~/Library/Application Support/MTMR")
ITEMS_JSON = os.path.join(SUPPORT_DIRECTORY, "items.json")
CAPSULE_STATE = os.path.join(SUPPORT_DIRECTORY, "capsule-state.json")
CAPSULE_EVENTS = os.path.join(SUPPORT_DIRECTORY, "capsule-events.jsonl")
CAPSULE_ADAPTER = os.path.join(SUPPORT_DIRECTORY, "capsule-touchbar-adapter.json")
MEDIA_STATE = os.path.join(SUPPORT_DIRECTORY, "media-state.json")
PET_SETTINGS = os.path.join(SUPPORT_DIRECTORY, "pet-settings.json")
PET_STATE = os.path.join(SUPPORT_DIRECTORY, "pet-state.json")
PET_PLUGIN_DIR = os.path.join(SUPPORT_DIRECTORY, "Plugins", "TouchBarPets")
APPEARANCE_SETTINGS = os.path.join(SUPPORT_DIRECTORY, "appearance-settings.json")
CUSTOM_WALLPAPER = os.path.join(SUPPORT_DIRECTORY, "touchbar-wallpaper.jpg")
ACCOUNT_SESSION_FILE = os.path.join(SUPPORT_DIRECTORY, "account-session.json")

def _mask_token(tok):
    s = str(tok or "").strip()
    if len(s) <= 8:
        return "****" if s else ""
    return f"{s[:4]}••••{s[-4:]}"

def read_account_public():
    default = {
        "loggedIn": False,
        "provider": "",
        "login": "",
        "name": "",
        "email": "",
        "avatarUrl": "",
        "htmlUrl": "",
        "tokenHint": "",
        "serverEndpoint": "",
    }
    try:
        data = json.load(open(ACCOUNT_SESSION_FILE))
        return {
            "loggedIn": bool(data.get("loggedIn")),
            "provider": str(data.get("provider") or ""),
            "login": str(data.get("login") or ""),
            "name": str(data.get("name") or ""),
            "email": str(data.get("email") or ""),
            "avatarUrl": str(data.get("avatarUrl") or ""),
            "htmlUrl": str(data.get("htmlUrl") or ""),
            "tokenHint": _mask_token(data.get("token")),
            "serverEndpoint": str(data.get("serverEndpoint") or ""),
        }
    except Exception:
        return default

def _write_account_file(data):
    os.makedirs(os.path.dirname(ACCOUNT_SESSION_FILE), exist_ok=True)
    tmp = ACCOUNT_SESSION_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    try:
        os.chmod(tmp, 0o600)
    except OSError:
        pass
    os.replace(tmp, ACCOUNT_SESSION_FILE)

def github_token_login(token):
    tok = str(token or "").strip()
    if not tok:
        raise ValueError("请输入 GitHub Personal Access Token")
    req = urllib.request.Request(
        "https://api.github.com/user",
        headers={
            "Authorization": f"Bearer {tok}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "TouchBar-OS/2.1",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            user = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        if e.code == 401:
            raise ValueError("Token 无效或已过期，请检查后重试")
        raise ValueError(f"GitHub 验证失败（HTTP {e.code}）")
    except Exception as e:
        raise ValueError(f"无法连接 GitHub API：{e}")
    login = str(user.get("login") or "")
    if not login:
        raise ValueError("未能获取到 GitHub 用户名")
    prev = {}
    try:
        prev = json.load(open(ACCOUNT_SESSION_FILE))
    except Exception:
        pass
    record = {
        "loggedIn": True,
        "provider": "github",
        "login": login,
        "name": str(user.get("name") or login),
        "email": str(user.get("email") or ""),
        "avatarUrl": str(user.get("avatar_url") or ""),
        "htmlUrl": str(user.get("html_url") or f"https://github.com/{login}"),
        "token": tok,
        "serverEndpoint": str(prev.get("serverEndpoint") or ""),
        "updatedAt": time.time(),
    }
    _write_account_file(record)
    return read_account_public()

def logout_account():
    prev_endpoint = ""
    try:
        prev_endpoint = str(json.load(open(ACCOUNT_SESSION_FILE)).get("serverEndpoint") or "")
    except Exception:
        pass
    _write_account_file({"loggedIn": False, "serverEndpoint": prev_endpoint})
    return read_account_public()

def save_email_server_config(endpoint, email):
    ep = str(endpoint or "").strip().rstrip("/")
    em = str(email or "").strip()
    cur = {}
    try:
        cur = json.load(open(ACCOUNT_SESSION_FILE))
    except Exception:
        pass
    cur["serverEndpoint"] = ep
    if em and not cur.get("loggedIn"):
        cur["email"] = em
    _write_account_file(cur)
    return read_account_public()
PROFILES_JSON = os.path.join(SUPPORT_DIRECTORY, "studio-profiles.json")
CAPSULE_TYPES = {"nowPlayingActivity": "capsule-primary", "appActivity": "capsule-secondary"}

WALLPAPER_PRESETS = [
    {"id": "pure-oled", "name": "纯粹 OLED 黑", "subtitle": "经典纯黑零光晕", "css": "linear-gradient(90deg,#000,#000)"},
    {"id": "aurora-flow", "name": "极光流光", "subtitle": "蓝青紫深邃北极光带", "css": "linear-gradient(90deg,#0a2448 0%,#0f707a 32%,#383d9e 66%,#6b2e8f 85%,#0d2e57 100%)"},
    {"id": "sunset-cyber", "name": "落日霓虹", "subtitle": "暖橙洋红紫赛博霞光", "css": "linear-gradient(90deg,#290f42 0%,#992461 28%,#eb5c47 56%,#f59933 78%,#571a70 100%)"},
    {"id": "midnight-ocean", "name": "午夜星海", "subtitle": "深海靛蓝与微光星点", "css": "linear-gradient(90deg,#081738 0%,#0f3d70 38%,#17576b 72%,#0a1f47 100%)"},
    {"id": "sakura-mist", "name": "樱雾微光", "subtitle": "柔粉紫雾搭配原生图标", "css": "linear-gradient(90deg,#29142e 0%,#7a3357 30%,#d1708f 55%,#703d6b 78%,#24142e 100%)"},
    {"id": "matrix-grid", "name": "极客星轨", "subtitle": "深钛微网格与微光脉冲", "css": "repeating-linear-gradient(90deg,rgba(61,230,173,0.16) 0 1px,transparent 1px 22px),linear-gradient(90deg,#0d1417 0%,#122624 50%,#0d171f 100%)"},
]

VALID_EDGE_ACTIONS = {"show-desktop", "hide-front-app", "mission-control", "switch-previous", "custom-shortcut", "hidden"}

def read_appearance_settings():
    default = {
        "wallpaperID": "pure-oled",
        "wallpaperOpacity": 0.58,
        "brightness": 1.0,
        "customWallpaperVersion": 0,
        "dockCapsuleSpacing": 3.0,
        "quickEdgeAction": "hidden",
        "quickEdgeShortcutName": "",
        "adaptBrowser": False,
        "adaptFinder": False,
        "adaptVideo": False,
        "preventTouchBarSleep": True,
    }
    try:
        data = json.load(open(APPEARANCE_SETTINGS))
        valid_ids = {p["id"] for p in WALLPAPER_PRESETS} | {"custom"}
        edge = data.get("quickEdgeAction")
        return {
            "wallpaperID": data.get("wallpaperID") if data.get("wallpaperID") in valid_ids else "pure-oled",
            "wallpaperOpacity": max(0.12, min(1.0, float(data.get("wallpaperOpacity", 0.58)))),
            "brightness": max(0.15, min(1.0, float(data.get("brightness", 1.0)))),
            "customWallpaperVersion": max(0, int(data.get("customWallpaperVersion", 0))),
            "dockCapsuleSpacing": max(0.0, min(16.0, float(data.get("dockCapsuleSpacing", 3.0)))),
            "quickEdgeAction": edge if edge in VALID_EDGE_ACTIONS else "hidden",
            "quickEdgeShortcutName": str(data.get("quickEdgeShortcutName") or "").strip(),
            "adaptBrowser": bool(data.get("adaptBrowser", False)),
            "adaptFinder": bool(data.get("adaptFinder", False)),
            "adaptVideo": bool(data.get("adaptVideo", False)),
            "preventTouchBarSleep": bool(data.get("preventTouchBarSleep", True)),
        }
    except Exception:
        return default

def write_appearance_settings(payload):
    existing = read_appearance_settings()
    valid_ids = {p["id"] for p in WALLPAPER_PRESETS} | {"custom"}
    wid = payload.get("wallpaperID", existing["wallpaperID"])
    edge = payload.get("quickEdgeAction", existing["quickEdgeAction"])
    settings = {
        "wallpaperID": wid if wid in valid_ids else existing["wallpaperID"],
        "wallpaperOpacity": max(0.12, min(1.0, float(payload.get("wallpaperOpacity", existing["wallpaperOpacity"])))),
        "brightness": max(0.15, min(1.0, float(payload.get("brightness", existing["brightness"])))),
        "customWallpaperVersion": max(0, int(payload.get("customWallpaperVersion", existing["customWallpaperVersion"]))),
        "dockCapsuleSpacing": max(0.0, min(16.0, float(payload.get("dockCapsuleSpacing", existing["dockCapsuleSpacing"])))),
        "quickEdgeAction": edge if edge in VALID_EDGE_ACTIONS else existing["quickEdgeAction"],
        "quickEdgeShortcutName": str(payload.get("quickEdgeShortcutName", existing["quickEdgeShortcutName"]) or "").strip(),
        "adaptBrowser": bool(payload.get("adaptBrowser", existing["adaptBrowser"])),
        "adaptFinder": bool(payload.get("adaptFinder", existing["adaptFinder"])),
        "adaptVideo": bool(payload.get("adaptVideo", existing["adaptVideo"])),
        "preventTouchBarSleep": bool(payload.get("preventTouchBarSleep", existing["preventTouchBarSleep"])),
    }
    os.makedirs(os.path.dirname(APPEARANCE_SETTINGS), exist_ok=True)
    tmp = APPEARANCE_SETTINGS + ".tmp"
    with open(tmp, "w") as f:
        json.dump(settings, f, ensure_ascii=False, indent=2)
    os.replace(tmp, APPEARANCE_SETTINGS)
    post_distributed_notification("local.mtmr.studio.appearance-changed")
    return settings

def save_custom_wallpaper_data_url(data_url):
    raw = str(data_url or "")
    if "," in raw:
        raw = raw.split(",", 1)[1]
    blob = base64.b64decode(raw)
    if len(blob) < 64 or len(blob) > 15 * 1024 * 1024:
        raise ValueError("图片大小需在 64B 至 15MB 之间")
    os.makedirs(os.path.dirname(CUSTOM_WALLPAPER), exist_ok=True)
    tmp_in = CUSTOM_WALLPAPER + ".upload"
    tmp_out = CUSTOM_WALLPAPER + ".out.jpg"
    with open(tmp_in, "wb") as f:
        f.write(blob)
    r = run(["sips", "-s", "format", "jpeg", "-Z", "2008", tmp_in, "--out", tmp_out])
    if r.returncode == 0 and os.path.exists(tmp_out):
        os.replace(tmp_out, CUSTOM_WALLPAPER)
        try:
            os.remove(tmp_in)
        except OSError:
            pass
    else:
        os.replace(tmp_in, CUSTOM_WALLPAPER)
    cur = read_appearance_settings()
    cur["wallpaperID"] = "custom"
    cur["customWallpaperVersion"] = int(cur.get("customWallpaperVersion", 0)) + 1
    return write_appearance_settings(cur)


BUILTIN_PROFILES = [
    {
        "id": "work-focus",
        "name": "办公专注",
        "builtIn": True,
        "appearance": {"wallpaperID": "midnight-ocean", "wallpaperOpacity": 0.45, "brightness": 0.90, "dockCapsuleSpacing": 3.0, "quickEdgeAction": "hidden"},
        "feedback": {"hapticWaveform": "mechanical", "hapticStrength": 2},
    },
    {
        "id": "media-vibe",
        "name": "影音氛围",
        "builtIn": True,
        "appearance": {"wallpaperID": "aurora-flow", "wallpaperOpacity": 0.72, "brightness": 1.0, "dockCapsuleSpacing": 2.0, "quickEdgeAction": "hidden"},
        "feedback": {"hapticWaveform": "overclocked", "hapticStrength": 3},
    },
    {
        "id": "pure-minimal",
        "name": "纯净 OLED",
        "builtIn": True,
        "appearance": {"wallpaperID": "pure-oled", "wallpaperOpacity": 0.50, "brightness": 0.85, "dockCapsuleSpacing": 4.0, "quickEdgeAction": "show-desktop"},
        "feedback": {"hapticWaveform": "standard", "hapticStrength": 1},
    },
]

def read_profiles():
    custom = []
    try:
        raw = json.load(open(PROFILES_JSON))
        if isinstance(raw, list):
            custom = raw
    except Exception:
        pass
    return BUILTIN_PROFILES + custom

def save_custom_profile(payload):
    name = str(payload.get("name") or "").strip()[:24]
    if not name:
        raise ValueError("预设名称不能为空")
    pid = "custom-" + hashlib.md5(f"{name}-{time.time()}".encode()).hexdigest()[:8]
    entry = {
        "id": pid,
        "name": name,
        "builtIn": False,
        "appearance": read_appearance_settings(),
        "feedback": read_feedback(),
        "layout": read_layout(),
    }
    custom = []
    try:
        raw = json.load(open(PROFILES_JSON))
        if isinstance(raw, list):
            custom = raw
    except Exception:
        pass
    custom.append(entry)
    os.makedirs(os.path.dirname(PROFILES_JSON), exist_ok=True)
    tmp = PROFILES_JSON + ".tmp"
    with open(tmp, "w") as f:
        json.dump(custom, f, ensure_ascii=False, indent=2)
    os.replace(tmp, PROFILES_JSON)
    return entry

def delete_custom_profile(profile_id):
    try:
        raw = json.load(open(PROFILES_JSON))
        if not isinstance(raw, list):
            return False
    except Exception:
        return False
    kept = [p for p in raw if p.get("id") != profile_id]
    tmp = PROFILES_JSON + ".tmp"
    with open(tmp, "w") as f:
        json.dump(kept, f, ensure_ascii=False, indent=2)
    os.replace(tmp, PROFILES_JSON)
    return True

def create_custom_pet_plugin(payload):
    name = str(payload.get("name") or "").strip()[:18]
    if not name:
        raise ValueError("桌宠名字不能为空")
    slug = "custom-" + hashlib.md5(f"{name}-{time.time()}".encode()).hexdigest()[:8]
    os.makedirs(PET_PLUGIN_DIR, exist_ok=True)
    custom_img_path = None
    data_url = str(payload.get("imageDataUrl") or "").strip()
    if data_url:
        raw = data_url.split(",", 1)[1] if "," in data_url else data_url
        blob = base64.b64decode(raw)
        if 32 <= len(blob) <= 5 * 1024 * 1024:
            raw_path = os.path.join(PET_PLUGIN_DIR, f"{slug}.upload")
            png_path = os.path.join(PET_PLUGIN_DIR, f"{slug}.png")
            with open(raw_path, "wb") as f:
                f.write(blob)
            r = run(["sips", "-s", "format", "png", "-Z", "96", raw_path, "--out", png_path])
            if r.returncode == 0 and os.path.exists(png_path):
                custom_img_path = png_path
                try: os.remove(raw_path)
                except OSError: pass
            else:
                os.replace(raw_path, png_path)
                custom_img_path = png_path
    manifest = {
        "id": slug,
        "name": name,
        "emoji": str(payload.get("emoji") or "🐾")[:4],
        "subtitle": str(payload.get("subtitle") or "自定义桌宠插件，支持喂食、丢球、听歌戴耳机")[:48],
        "category": "plugin",
        "version": "1.0.0",
        "accentHex": str(payload.get("accentHex") or "#5e5ce6"),
        "snackLabel": str(payload.get("snackLabel") or "小零食")[:8],
        "speechBubble": str(payload.get("speechBubble") or "Hi~")[:10],
        "speed": max(20.0, min(65.0, float(payload.get("speed", 38)))),
        "animations": ["walk", "jump", "chase", "eat"],
    }
    if custom_img_path:
        manifest["customImagePath"] = custom_img_path
    out_file = os.path.join(PET_PLUGIN_DIR, f"{slug}.json")
    with open(out_file, "w") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
    settings = write_pet_settings({"activePetID": slug})
    return manifest, settings

PET_CATALOG = [
    {"id": "pixel-cat", "name": "像素橘猫", "emoji": "🐱", "subtitle": "散步打盹冒 zZ，点地丢逗猫球，投喂小鱼干亲密度 +2", "snackLabel": "小鱼干", "category": "builtin", "version": "1.0.0", "accent": "#ff9f43"},
    {"id": "neon-shiba", "name": "霓虹小柴", "emoji": "🐕", "subtitle": "摇尾小跑追逐萤火虫，滑指跟跑，投喂骨头冒星光", "snackLabel": "脆骨头", "category": "builtin", "version": "1.0.0", "accent": "#f7b731"},
    {"id": "bouncy-slime", "name": "果冻史莱姆", "emoji": "🟢", "subtitle": "Q 弹挤压拉伸跳动，轻戳弹跳吐泡，投喂能量晶成长", "snackLabel": "能量晶", "category": "builtin", "version": "1.0.0", "accent": "#2ed573"},
    {"id": "cyber-duck", "name": "赛博像素鸭", "emoji": "🐥", "subtitle": "戴霓虹墨镜巡航，拍拍嘎嘎冒音符，投喂面包屑冲刺", "snackLabel": "面包屑", "category": "builtin", "version": "1.0.0", "accent": "#ffd32a"},
]


def load_pet_catalog():
    pets = list(PET_CATALOG)
    seen = {p["id"] for p in pets}
    if os.path.isdir(PET_PLUGIN_DIR):
        for name in sorted(os.listdir(PET_PLUGIN_DIR)):
            if not name.endswith(".json") or name == "installed-pets.json":
                continue
            try:
                manifest = json.load(open(os.path.join(PET_PLUGIN_DIR, name)))
                pid = str(manifest.get("id") or "").strip()
                if pid and pid not in seen:
                    seen.add(pid)
                    pets.append({
                        "id": pid,
                        "name": str(manifest.get("name") or pid),
                        "emoji": str(manifest.get("emoji") or "🐾"),
                        "subtitle": str(manifest.get("subtitle") or "自定义桌宠插件"),
                        "snackLabel": str(manifest.get("snackLabel") or "零食"),
                        "category": "plugin",
                        "version": str(manifest.get("version") or "1.0.0"),
                        "accent": str(manifest.get("accentHex") or "#0a84ff"),
                    })
            except Exception:
                continue
    return pets

_cf_lib = None
def post_distributed_notification(notification_name):
    """Instant <1ms DistributedNotificationCenter push to the running MTMR engine."""
    global _cf_lib
    try:
        if _cf_lib is None:
            cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
            cf.CFNotificationCenterGetDistributedCenter.restype = ctypes.c_void_p
            cf.CFStringCreateWithCString.restype = ctypes.c_void_p
            cf.CFStringCreateWithCString.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_uint32]
            cf.CFNotificationCenterPostNotificationWithOptions.argtypes = [
                ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_ulong
            ]
            cf.CFRelease.argtypes = [ctypes.c_void_p]
            _cf_lib = cf
        center = _cf_lib.CFNotificationCenterGetDistributedCenter()
        name = _cf_lib.CFStringCreateWithCString(None, notification_name.encode("utf-8"), 0x08000100)
        _cf_lib.CFNotificationCenterPostNotificationWithOptions(center, name, None, None, 3)
        _cf_lib.CFRelease(name)
        return True
    except Exception:
        return False

def post_preset_changed_notification():
    return post_distributed_notification("local.mtmr.studio.preset-changed")

def read_pet_settings():
    default = {"enabled": True, "idleSeconds": 30, "activePetID": "pixel-cat", "affectionByPet": {}}
    try:
        data = json.load(open(PET_SETTINGS))
        valid_ids = {p["id"] for p in load_pet_catalog()}
        aff = data.get("affectionByPet") if isinstance(data.get("affectionByPet"), dict) else {}
        return {
            "enabled": bool(data.get("enabled", True)),
            "idleSeconds": max(5, min(600, int(data.get("idleSeconds", 30)))),
            "activePetID": data.get("activePetID") if data.get("activePetID") in valid_ids else "pixel-cat",
            "affectionByPet": aff,
        }
    except Exception:
        return default

def read_pet_state():
    fallback = {
        "pluginId": "local.mtmr.touchbar-pets",
        "version": "1.0.0",
        "mode": "off",
        "isActive": False,
        "activePetID": read_pet_settings()["activePetID"],
        "affection": 1,
        "affectionByPet": {},
        "installedCount": len(load_pet_catalog()),
        "pluginDir": PET_PLUGIN_DIR,
    }
    try:
        data = json.load(open(PET_STATE))
        fallback.update(data)
    except Exception:
        pass
    return fallback

def write_pet_settings(payload):
    valid_ids = {p["id"] for p in load_pet_catalog()}
    existing = read_pet_settings()
    aff = existing.get("affectionByPet") or {}
    if isinstance(payload.get("affectionByPet"), dict):
        aff = payload["affectionByPet"]
    settings = {
        "enabled": bool(payload.get("enabled", existing["enabled"])),
        "idleSeconds": max(5, min(600, int(payload.get("idleSeconds", existing["idleSeconds"])))),
        "activePetID": payload.get("activePetID") if payload.get("activePetID") in valid_ids else existing["activePetID"],
        "affectionByPet": aff,
    }
    tmp = PET_SETTINGS + ".tmp"
    with open(tmp, "w") as f:
        json.dump(settings, f, ensure_ascii=False, indent=2)
    os.replace(tmp, PET_SETTINGS)
    post_distributed_notification("local.mtmr.studio.pet-changed")
    return settings

def _legacy_hid_keycode(item):
    if item.get("action") == "hidKey" and isinstance(item.get("keycode"), int):
        return item["keycode"]
    for act in item.get("actions") or []:
        if act.get("trigger") == "singleTap" and act.get("action") == "hidKey" and isinstance(act.get("keycode"), int):
            return act["keycode"]
    return None

def read_preview_assets():
    icons, suppressed, labels = {}, [], {}
    try:
        items = json.load(open(ITEMS_JSON))
        has_island = any(it.get("type") in CAPSULE_TYPES for it in items)
        has_play = any(it.get("type") == "musicCapsule" or _legacy_hid_keycode(it) == 16 for it in items)
        for idx, it in enumerate(items):
            iid = layout_id(it, idx)
            img = it.get("image") or {}
            if isinstance(img, dict) and img.get("base64"):
                icons[iid] = "data:image/png;base64," + img["base64"]
            if it.get("title"):
                labels[iid] = str(it["title"])
            code = _legacy_hid_keycode(it)
            if has_play and it.get("type") == "staticButton" and code in (17, 18) or (has_play and has_island and it.get("type") == "staticButton" and code == 16):
                suppressed.append(iid)
    except Exception:
        pass

    running = []
    try:
        # Lightweight query of currently running foreground/regular GUI apps matching catalog bundle IDs.
        ps_out = subprocess.check_output(["ps", "-axo", "comm="], text=True)
        cat_map = {a["path"]: a for a in catalog()}
        seen = set()
        for line in ps_out.splitlines():
            p = line.strip()
            idx = p.find(".app/")
            if idx < 0:
                continue
            app_path = p[:idx + 4]
            info = cat_map.get(app_path)
            if info and info["bundleId"] not in seen:
                seen.add(info["bundleId"])
                running.append({
                    "bundleId": info["bundleId"],
                    "name": info["name"],
                    "hasIcon": bool(info["iconPath"]),
                })
    except Exception:
        pass

    media = {"isRunning": False, "isPlaying": False}
    try:
        with open(MEDIA_STATE) as f:
            media = json.load(f)
    except (OSError, ValueError):
        pass

    return {"icons": icons, "suppressed": suppressed, "labels": labels, "runningApps": running[:12], "media": media}

def read_persistent():
    # 「常用」分组 Dock 的独立预设（items.json → group → dock.apps）
    try:
        items = json.load(open(ITEMS_JSON))
        for it in items:
            if it.get("type") == "group":
                for sub in it.get("items", []):
                    if sub.get("type") == "dock":
                        return sub.get("apps", [])
    except Exception:
        pass
    return []

def read_feedback():
    haptic = run(["defaults", "read", DOMAIN, HAPTIC_KEY])
    strength = run(["defaults", "read", DOMAIN, STRENGTH_KEY])
    haptic_release = run(["defaults", "read", DOMAIN, HAPTIC_RELEASE_KEY])
    haptic_waveform = run(["defaults", "read", DOMAIN, HAPTIC_WAVEFORM_KEY])
    custom_p1 = run(["defaults", "read", DOMAIN, HAPTIC_CUSTOM_P1_KEY])
    custom_p2 = run(["defaults", "read", DOMAIN, HAPTIC_CUSTOM_P2_KEY])
    custom_delay = run(["defaults", "read", DOMAIN, HAPTIC_CUSTOM_DELAY_KEY])
    sound = run(["defaults", "read", DOMAIN, SOUND_KEY])
    sound_name = run(["defaults", "read", DOMAIN, SOUND_NAME_KEY])
    volume = run(["defaults", "read", DOMAIN, SOUND_VOLUME_KEY])
    try:
        strength_value = max(1, min(3, int(strength.stdout.strip())))
    except (ValueError, TypeError):
        strength_value = 2
    try:
        p1_val = max(1, min(6, int(custom_p1.stdout.strip())))
    except (ValueError, TypeError):
        p1_val = 6
    try:
        p2_val = max(0, min(6, int(custom_p2.stdout.strip())))
    except (ValueError, TypeError):
        p2_val = 3
    try:
        delay_val = max(6, min(35, int(custom_delay.stdout.strip())))
    except (ValueError, TypeError):
        delay_val = 14
    try:
        volume_value = max(0, min(1, float(volume.stdout.strip())))
    except (ValueError, TypeError):
        volume_value = 0.35
    wf_value = haptic_waveform.stdout.strip()
    name_value = sound_name.stdout.strip()
    return {
        "haptic": haptic.stdout.strip() == "1" if haptic.returncode == 0 else True,
        "hapticStrength": strength_value,
        "hapticRelease": haptic_release.stdout.strip() == "1" if haptic_release.returncode == 0 else False,
        "hapticWaveform": wf_value if wf_value in VALID_WAVEFORMS else "standard",
        "hapticCustomPrimaryID": p1_val,
        "hapticCustomSecondaryID": p2_val,
        "hapticCustomDelayMs": delay_val,
        "sound": sound.stdout.strip() == "1" if sound.returncode == 0 else False,
        "soundName": name_value if name_value in SOUND_NAMES else "Tink",
        "soundVolume": volume_value,
    }

def read_capsules():
    try:
        items = json.load(open(ITEMS_JSON))
        types = {it.get("type") for it in items}
        return {"nowPlaying": "nowPlayingActivity" in types,
                "appActivity": "appActivity" in types}
    except Exception:
        return {"nowPlaying": False, "appActivity": False}

def layout_id(item, index):
    """Stable editor IDs never enter MTMR's ranking or interaction logic."""
    item_type = item.get("type", "")
    return CAPSULE_TYPES.get(item_type) or item.get("studioID") or f"item-{index}"

def read_layout():
    try:
        items = json.load(open(ITEMS_JSON))
        return [{"id": layout_id(item, index), "type": item.get("type", "unknown"),
                 "align": item.get("align", "center"),
                 "width": item.get("width") if isinstance(item.get("width"), (int, float)) else None}
                for index, item in enumerate(items)]
    except Exception:
        return []

def update_capsules(items, capsules):
    old = {it.get("type"): (index, copy.deepcopy(it)) for index, it in enumerate(items)
           if it.get("type") in CAPSULE_TYPES}
    items[:] = [it for it in items if it.get("type") not in CAPSULE_TYPES]
    for item_type, enabled_key in (("nowPlayingActivity", "nowPlaying"),
                                   ("appActivity", "appActivity")):
        if not capsules[enabled_key]:
            continue
        if item_type in old:
            index, item = old[item_type]
            item["studioID"] = CAPSULE_TYPES[item_type]
            items.insert(min(index, len(items)), item)
            continue
        item = {"type": item_type, "studioID": CAPSULE_TYPES[item_type]}
        dock_index = next((i for i, it in enumerate(items) if it.get("type") == "dock"), len(items))
        if item_type == "nowPlayingActivity":
            item["align"] = "left"
            items.insert(dock_index, item)
        else:
            item["align"] = "right"
            insert_at = next((i for i in range(dock_index + 1, len(items))
                              if items[i].get("align") == "right"), len(items))
            items.insert(insert_at, item)

def update_layout(items, layout):
    """Apply zone/order/width while retaining every unknown MTMR field and root item."""
    if not isinstance(layout, list):
        return
    current = {layout_id(item, index): item for index, item in enumerate(items)}
    ordered, used = [], set()
    for entry in layout:
        if not isinstance(entry, dict):
            continue
        identifier = str(entry.get("id", ""))
        item = current.get(identifier)
        if item is None or identifier in used:
            continue
        used.add(identifier)
        item["studioID"] = identifier
        if item.get("type") in CAPSULE_TYPES:
            item["studioID"] = CAPSULE_TYPES[item["type"]]
        align = entry.get("align")
        if align in ("left", "center", "right"):
            item["align"] = align
        width = entry.get("width")
        if width is None:
            item.pop("width", None)
        else:
            item["width"] = max(24, min(800, int(width)))
        ordered.append(item)
    items[:] = ordered + [item for index, item in enumerate(items)
                          if layout_id(item, index) not in used]

def write_state_only(persistent, feedback, capsules, layout=None):
    # 原子写入，避免 MTMR 的文件监听读到只写了一半的 JSON。
    try:
        items = json.load(open(ITEMS_JSON))
        original_items = copy.deepcopy(items)
        for it in items:
            if it.get("type") == "group":
                for sub in it.get("items", []):
                    if sub.get("type") == "dock":
                        sub["apps"] = list(persistent)
                        sub["autoResize"] = True
        update_capsules(items, capsules)
        update_layout(items, layout)
        if items != original_items:
            temporary = ITEMS_JSON + ".studio-tmp"
            with open(temporary, "w") as f:
                json.dump(items, f, ensure_ascii=False, indent=2)
            os.replace(temporary, ITEMS_JSON)
    except Exception as e:
        return False, str(e)
    run(["defaults", "write", DOMAIN, HAPTIC_KEY, "-bool", "true" if feedback["haptic"] else "false"])
    run(["defaults", "write", DOMAIN, STRENGTH_KEY, "-int", str(feedback["hapticStrength"])])
    run(["defaults", "write", DOMAIN, HAPTIC_RELEASE_KEY, "-bool", "true" if feedback.get("hapticRelease", False) else "false"])
    wf = feedback.get("hapticWaveform", "standard")
    run(["defaults", "write", DOMAIN, HAPTIC_WAVEFORM_KEY, wf if wf in VALID_WAVEFORMS else "standard"])
    run(["defaults", "write", DOMAIN, HAPTIC_CUSTOM_P1_KEY, "-int", str(max(1, min(6, int(feedback.get("hapticCustomPrimaryID", 6)))))])
    run(["defaults", "write", DOMAIN, HAPTIC_CUSTOM_P2_KEY, "-int", str(max(0, min(6, int(feedback.get("hapticCustomSecondaryID", 3)))))])
    run(["defaults", "write", DOMAIN, HAPTIC_CUSTOM_DELAY_KEY, "-int", str(max(6, min(35, int(feedback.get("hapticCustomDelayMs", 14)))))])
    run(["defaults", "write", DOMAIN, SOUND_KEY, "-bool", "true" if feedback["sound"] else "false"])
    run(["defaults", "write", DOMAIN, SOUND_NAME_KEY, feedback["soundName"]])
    run(["defaults", "write", DOMAIN, SOUND_VOLUME_KEY, "-float", str(feedback["soundVolume"])])
    return True, ""

def sync_state_live(persistent, feedback, capsules, layout=None):
    ok, err = write_state_only(persistent, feedback, capsules, layout)
    if not ok:
        return False, err, False
    notified = post_preset_changed_notification()
    return True, "", notified

def save_state(persistent, feedback, capsules, layout=None):
    ok, err = write_state_only(persistent, feedback, capsules, layout)
    if not ok:
        return False, err, False
    # All saved changes use a real engine restart. The Studio process and its unsaved web draft
    # stay alive, while only the saved items.json/defaults are loaded by the new MTMR process.
    try:
        restart_integrated_engine(os.environ.get("MTMR_STUDIO_ENGINE"))
    except Exception as e:
        return False, "设置已保存，但 MTMR 自动重启失败：" + str(e), False
    return True, "", True

class Handler(SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _json(self, obj, code=200):
        body = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/logo.png":
            logo_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "logo.png")
            if os.path.isfile(logo_path):
                data = open(logo_path, "rb").read()
                self.send_response(200)
                self.send_header("Content-Type", "image/png")
                self.send_header("Cache-Control", "max-age=3600")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
                return
            self.send_response(404)
            self.end_headers()
            return
        if url.path == "/api/capsules/state":
            try:
                with open(CAPSULE_STATE) as f:
                    snapshot = json.load(f)
                try:
                    with open(CAPSULE_ADAPTER) as f:
                        receipt = json.load(f)
                    # A receipt is written on content changes, not as a constant file-writing heartbeat.
                    # Check the real process separately so a quiet but live engine remains "synced".
                    pid = int(receipt.get("processID", 0))
                    if receipt.get("connected"):
                        try:
                            os.kill(pid, 0)
                        except (ProcessLookupError, ValueError):
                            receipt["connected"] = False
                        except PermissionError:
                            pass
                    snapshot["touchBar"] = receipt
                except (OSError, ValueError):
                    snapshot["touchBar"] = {"connected": False}
                self._json(snapshot)
            except (OSError, ValueError) as e:
                self._json({"ready": False, "error": str(e)}, 503)
        elif url.path == "/api/capsules/events":
            try:
                after = int(parse_qs(url.query).get("after", ["0"])[0])
                events = []
                with open(CAPSULE_EVENTS) as f:
                    for line in f:
                        if line.strip():
                            event = json.loads(line)
                            if int(event.get("revision", 0)) > after:
                                events.append(event)
                self._json({"events": events[-100:], "count": len(events)})
            except (OSError, ValueError) as e:
                self._json({"events": [], "error": str(e)}, 503)
        elif url.path == "/api/apps":
            self._json([{k: v for k, v in a.items() if k != "iconPath"} | {"hasIcon": bool(a["iconPath"])}
                        for a in catalog()])
        elif url.path == "/api/state":
            self._json({"persistent": read_persistent(), "feedback": read_feedback(),
                        "capsules": read_capsules(), "layout": read_layout()})
        elif url.path == "/api/preview-assets":
            self._json(read_preview_assets())
        elif url.path == "/api/pet":
            self._json({"settings": read_pet_settings(), "catalog": load_pet_catalog(), "state": read_pet_state()})
        elif url.path == "/api/appearance":
            self._json({
                "settings": read_appearance_settings(),
                "presets": WALLPAPER_PRESETS,
                "hasCustomWallpaper": os.path.exists(CUSTOM_WALLPAPER),
            })
        elif url.path == "/api/profiles":
            self._json({"profiles": read_profiles()})
        elif url.path == "/api/account":
            self._json({"account": read_account_public()})
        elif url.path == "/api/config-backup":
            backup = {
                "app": "TouchBar OS",
                "version": "2.1.0",
                "exportedAt": time.time(),
                "persistent": read_persistent(),
                "layout": read_layout(),
                "feedback": read_feedback(),
                "capsules": read_capsules(),
                "appearance": read_appearance_settings(),
                "pet": read_pet_settings(),
            }
            data = json.dumps(backup, ensure_ascii=False, indent=2).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Disposition", 'attachment; filename="TouchBar-OS-backup.json"')
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        elif url.path == "/api/appearance/wallpaper-image":
            if not os.path.exists(CUSTOM_WALLPAPER):
                self.send_error(404); return
            data = Path(CUSTOM_WALLPAPER).read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "image/jpeg")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        elif url.path.startswith("/icon/"):
            bid = url.path[len("/icon/"):-4] if url.path.endswith(".png") else None
            app = next((a for a in catalog() if a["bundleId"] == bid), None)
            if not app or not app["iconPath"]:
                self.send_error(404); return
            cache = ICON_CACHE / (hashlib.md5(bid.encode()).hexdigest() + ".png")
            if not cache.exists():
                r = run(["sips", "-s", "format", "png", "-z", "64", "64",
                         app["iconPath"], "--out", str(cache)])
                if r.returncode != 0 or not cache.exists():
                    self.send_error(404); return
            data = cache.read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", "image/png")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        else:
            super().do_GET()

    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
            if self.path == "/api/preview-sound":
                name = str(body.get("soundName", "Tink"))
                if name not in SOUND_NAMES:
                    name = "Tink"
                volume = max(0, min(1, float(body.get("soundVolume", 0.35))))
                subprocess.Popen(["/usr/bin/afplay", "-v", str(volume),
                                  f"/System/Library/Sounds/{name}.aiff"])
                self._json({"ok": True})
                return
            if self.path == "/api/preview-haptic":
                if "hapticStrength" in body:
                    run(["defaults", "write", DOMAIN, STRENGTH_KEY, "-int", str(max(1, min(3, int(body.get("hapticStrength", 2)))))])
                if "hapticWaveform" in body and body["hapticWaveform"] in VALID_WAVEFORMS:
                    run(["defaults", "write", DOMAIN, HAPTIC_WAVEFORM_KEY, str(body["hapticWaveform"])])
                if "hapticCustomPrimaryID" in body:
                    run(["defaults", "write", DOMAIN, HAPTIC_CUSTOM_P1_KEY, "-int", str(max(1, min(6, int(body["hapticCustomPrimaryID"]))))])
                if "hapticCustomSecondaryID" in body:
                    run(["defaults", "write", DOMAIN, HAPTIC_CUSTOM_P2_KEY, "-int", str(max(0, min(6, int(body["hapticCustomSecondaryID"]))))])
                if "hapticCustomDelayMs" in body:
                    run(["defaults", "write", DOMAIN, HAPTIC_CUSTOM_DELAY_KEY, "-int", str(max(6, min(35, int(body["hapticCustomDelayMs"]))))])
                ok = post_distributed_notification("local.mtmr.studio.preview-haptic")
                self._json({"ok": ok})
                return
            if self.path == "/api/account/github-login":
                acc = github_token_login(body.get("token"))
                self._json({"ok": True, "account": acc})
                return
            if self.path == "/api/account/logout":
                acc = logout_account()
                self._json({"ok": True, "account": acc})
                return
            if self.path == "/api/account/email-code":
                ep = str(body.get("serverEndpoint") or "").strip().rstrip("/")
                em = str(body.get("email") or "").strip()
                save_email_server_config(ep, em)
                if not em or "@" not in em:
                    self._json({"ok": False, "error": "请输入有效的邮箱地址"}, 400); return
                if not ep:
                    self._json({
                        "ok": False,
                        "error": "邮箱验证码需对接你的云端后端服务；目前未配置服务器地址，建议先使用左侧「GitHub Token 零服务器直接登录」✓"
                    }, 400); return
                req = urllib.request.Request(
                    f"{ep}/auth/send-code",
                    data=json.dumps({"email": em}).encode("utf-8"),
                    headers={"Content-Type": "application/json", "User-Agent": "TouchBar-OS/2.1"},
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=10) as resp:
                    res = json.loads(resp.read().decode("utf-8") or "{}")
                self._json({"ok": True, "result": res, "account": read_account_public()})
                return
            if self.path == "/api/profiles/save":
                entry = save_custom_profile(body)
                self._json({"ok": True, "profile": entry, "profiles": read_profiles()})
                return
            if self.path == "/api/profiles/delete":
                ok = delete_custom_profile(str(body.get("id", "")))
                self._json({"ok": ok, "profiles": read_profiles()})
                return
            if self.path == "/api/profiles/apply":
                pid = str(body.get("id", ""))
                prof = next((p for p in read_profiles() if p.get("id") == pid), None)
                if not prof:
                    self._json({"ok": False, "error": "预设不存在"}, 404); return
                new_app = write_appearance_settings(prof.get("appearance") or {})
                cur_fb = read_feedback()
                cur_fb.update(prof.get("feedback") or {})
                sync_state_live(read_persistent(), cur_fb, read_capsules(), prof.get("layout"))
                self._json({"ok": True, "appearance": new_app, "feedback": read_feedback(), "layout": read_layout()})
                return
            if self.path == "/api/pet/create-custom":
                manifest, settings = create_custom_pet_plugin(body)
                self._json({"ok": True, "pet": manifest, "settings": settings, "catalog": load_pet_catalog()})
                return
            if self.path == "/api/pet/celebrate":
                ok = post_distributed_notification("local.mtmr.studio.pet-celebrate")
                self._json({"ok": ok})
                return
            if self.path == "/api/appearance":
                settings = write_appearance_settings(body)
                self._json({"ok": True, "settings": settings, "hasCustomWallpaper": os.path.exists(CUSTOM_WALLPAPER)})
                return
            if self.path == "/api/appearance/wallpaper-upload":
                settings = save_custom_wallpaper_data_url(body.get("dataUrl", ""))
                self._json({"ok": True, "settings": settings, "hasCustomWallpaper": True})
                return
            if self.path == "/api/pet":
                settings = write_pet_settings(body)
                self._json({"ok": True, "settings": settings, "state": read_pet_state()})
                return
            if self.path == "/api/pet/mode":
                active = bool(body.get("active", True))
                if body.get("activePetID") is not None:
                    write_pet_settings(body)
                notif = "local.mtmr.studio.pet-enter" if active else "local.mtmr.studio.pet-exit"
                ok = post_distributed_notification(notif)
                self._json({"ok": ok, "active": active})
                return
            if self.path == "/api/pet/feed":
                ok = post_distributed_notification("local.mtmr.studio.pet-feed")
                self._json({"ok": ok})
                return
            if self.path == "/api/pet/cycle":
                ok = post_distributed_notification("local.mtmr.studio.pet-cycle")
                self._json({"ok": ok})
                return
            if self.path == "/api/pet/open-dir":
                os.makedirs(PET_PLUGIN_DIR, exist_ok=True)
                subprocess.Popen(["open", PET_PLUGIN_DIR])
                self._json({"ok": True, "path": PET_PLUGIN_DIR})
                return
            if self.path == "/api/pet/preview":
                if body:
                    write_pet_settings(body)
                ok = post_distributed_notification("local.mtmr.studio.pet-enter")
                self._json({"ok": ok})
                return
            if self.path not in ("/api/save", "/api/sync"):
                self.send_error(404); return
            persistent = [str(x) for x in body.get("persistent", [])]
            feedback = {
                "haptic": bool(body.get("haptic", True)),
                "hapticStrength": max(1, min(3, int(body.get("hapticStrength", 2)))),
                "hapticRelease": bool(body.get("hapticRelease", False)),
                "hapticWaveform": str(body.get("hapticWaveform", "standard")),
                "hapticCustomPrimaryID": max(1, min(6, int(body.get("hapticCustomPrimaryID", 6)))),
                "hapticCustomSecondaryID": max(0, min(6, int(body.get("hapticCustomSecondaryID", 3)))),
                "hapticCustomDelayMs": max(6, min(35, int(body.get("hapticCustomDelayMs", 14)))),
                "sound": bool(body.get("sound", False)),
                "soundName": str(body.get("soundName", "Tink")),
                "soundVolume": max(0, min(1, float(body.get("soundVolume", 0.35)))),
            }
            if feedback["soundName"] not in SOUND_NAMES:
                feedback["soundName"] = "Tink"
            capsules = {"nowPlaying": bool(body.get("nowPlaying", True)),
                        "appActivity": bool(body.get("appActivity", True))}
            if self.path == "/api/sync":
                ok, err, hot_synced = sync_state_live(persistent, feedback, capsules, body.get("layout"))
                self._json({"ok": ok, "error": err, "restarted": False, "hotSynced": hot_synced,
                            "state": {"persistent": read_persistent(), "feedback": read_feedback(),
                                      "capsules": read_capsules(), "layout": read_layout()}})
                return
            ok, err, restarted = save_state(persistent, feedback, capsules, body.get("layout"))
            self._json({"ok": ok, "error": err, "restarted": restarted,
                        "state": {"persistent": read_persistent(), "feedback": read_feedback(),
                                  "capsules": read_capsules(), "layout": read_layout()}})
        except Exception as e:
            self._json({"ok": False, "error": str(e)}, 500)

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=7100)
    ap.add_argument("--host", default="127.0.0.1")
    args, _ = ap.parse_known_args()
    os.chdir(ROOT)
    print(f"MTMR Studio → http://{args.host}:{args.port}/")
    HTTPServer((args.host, args.port), Handler).serve_forever()
