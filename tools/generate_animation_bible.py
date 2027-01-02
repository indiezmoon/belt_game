#!/usr/bin/env python3
"""
Generate a complete, unique-per-character animation & visual design bible
(`animation_bible_180.json`) for all 180 characters (P001..P180) from
`charactors/180_characters_stats.xlsx` and existing folder/profile metadata.
"""

import json
import os
import re
import openpyxl
from PIL import Image

ROOT = "/storage/emulated/0/Works/belt_game"
CHAR_DIR = os.path.join(ROOT, "charactors")
XLSX_PATH = os.path.join(CHAR_DIR, "180_characters_stats.xlsx")
OUT_PATH = "/data/data/com.termux/files/home/.gemini/antigravity-cli/brain/4ca3165f-aa99-4fc6-97be-1b5a615a4ef6/scratch/animation_bible_180.json"

# Bespoke curated visual + animation choreography specs for P001..P015 (verified against profile.png & xlsx)
CURATED = {
    "P001": {
        "outfit": "Neat side-parted dark charcoal-brown hair, round dark-rimmed eyeglasses, tailored dark charcoal-navy business suit jacket, crisp white collared dress shirt, dark slate-black tie, dark dress trousers, dark leather dress shoes.",
        "build": "47yo tall broad-shouldered Korean executive man (185.3cm, 94.6kg), sturdy upright build.",
        "idle_style": "Composed upright executive posture; gently lifts right hand to press upper chest/sternum in frames 2-3 (chronic acid reflux), then lowers back cleanly.",
        "walk_style": "Measured authoritative executive stride with crisp natural contra-lateral arm swing.",
        "attack_style": "Commanding heavy executive cross-punch (windup -> sharp jab lunge -> full driving power cross punch with subtle dark ink swoosh -> balanced fighting guard).",
        "hit_style": "Recoils clutching upper chest/stomach (acid reflux) with tight grimace behind glasses.",
        "stun_style": "Wobbly dazed executive stance rubbing temple/swaying with pale-yellow ink stars & spirals.",
        "death_style": "Clutches chest, drops to knees, collapses onto side/stomach with glasses still on.",
    },
    "P002": {
        "outfit": "Tired low dark-brown ponytail with loose front wisps, round thin dark glasses with faint dark under-eye fatigue circles, dark charcoal-navy quilted sleeveless work vest over heather-gray long-sleeve shirt, red-dipped rubber-coated logistics work gloves, dark cargo work pants, sturdy dark work boots.",
        "build": "36yo wiry slender Korean woman (157.8cm, 48.9kg), tough night-shift logistics worker physique.",
        "idle_style": "Fatigued night-shift stance; shoulders droop slightly as she brings one red-gloved hand near eye/mouth suppressing a drowsy yawn or rubbing tired eyes (chronic shift-work sleep disorder), then snaps back alert.",
        "walk_style": "Brisk, wiry, slightly forward-leaning warehouse hustle stride with clear alternating swing of her red-gloved arms opposite her boots.",
        "attack_style": "Fierce Skirmisher red-gloved power hook & heavy box-heave combo (crouched coiled windup -> explosive dash step -> ferocious sweeping red-gloved right cross-hook with bold ink motion arc -> snappy low guard). Pure 180-deg back view upward-forward heavy heave-punch in attack_up.",
        "hit_style": "Staggers back clutching temples/eyes from sleep-deprived vertigo, red gloves raised defensively.",
        "stun_style": "Half-asleep nodding-off dizzy sway, knees bending drowsily with orbiting ink swirls and pale-yellow stars.",
        "death_style": "Drops to knees clutching forehead from utter exhaustion, collapses face-down/sideways flat on the floor.",
    },
    "P003": {
        "outfit": "Messy shoulder-length dark brown wavy hair with bangs, thin dark rectangular glasses, pale weary expression, oversized muted sage-green crewneck sweatshirt, relaxed dark charcoal sweatpants, worn off-white/gray canvas sneakers.",
        "build": "26yo average-build young Korean woman (157.3cm, 58.0kg), slightly slouched restless posture.",
        "idle_style": "Anxious slouched jobseeker stance; nervously shifts weight and briefly presses both hands / right hand to lower abdomen with worried frown (IBS flare-up), then relaxes hands back into loose sweatshirt sleeves.",
        "walk_style": "Slightly slouched, restless sneaker stride with loose sage-green sweatshirt sleeves swinging naturally contra-lateral to her legs.",
        "attack_style": "Unhinged Madness-10/10 Scout frenzied wild lunge-flail! (tense hunched coil with wide manic eyes behind glasses -> frantic forward charge -> wild desperate sweeping claw/slap-punch thrust with messy hair flying and energetic ink motion lines -> panting hunched stance). Pure 180-deg back view frantic upward-forward flail-strike in attack_up.",
        "hit_style": "Doubles over sharply clutching lower stomach (IBS pain) while recoiling backward.",
        "stun_style": "Overwhelmed dizzy wobble clutching both sides of head through messy hair, ink spirals & stars orbiting above.",
        "death_style": "Drops onto knees hugging stomach in pain, then curls up defeated on her side.",
    },
    "P004": {
        "outfit": "Neat chin-length dark brown bob hair, dark rectangular glasses, composed scholarly 49yo face, crisp off-white/ivory researcher lab coat worn open over muted slate-teal collared button-up blouse, dark tailored slacks, neat dark flat dress shoes.",
        "build": "49yo poised Korean woman (158.0cm, 57.8kg), upright intellectual senior researcher bearing.",
        "idle_style": "Calm analytical posture; gently adjusts glasses bridge with right fingertips and briefly dabs/touches nose (mild seasonal rhinitis), then returns hand cleanly to side.",
        "walk_style": "Crisp, brisk, upright academic stride with open ivory lab coat hem fluttering subtly and clean natural contra-lateral arm swing.",
        "attack_style": "IQ-145 Weakness-Exploit Skirmisher surgical precision palm/chop thrust! (calculated balanced stance sighting weak spot -> sharp disciplined forward step -> razor-focused straight spear-hand / crisp open-palm strike with sleek ink speed lines and lab coat flaring -> cool composed recovery). Pure 180-deg back view straight-ahead precision strike in attack_up.",
        "hit_style": "Sharp startled recoil steadying her glasses with one hand while wincing/stumbling back.",
        "stun_style": "Dazed scholarly sway with slightly tilted head trying to focus through glasses, crisp ink swirls & stars above.",
        "death_style": "Sinks cleanly to one knee steadying herself with one palm on floor, then collapses gracefully sideways with lab coat draped.",
    },
    "P005": {
        "outfit": "Short neat dark brown hair, rectangular thin-rimmed glasses, warm sturdy 43yo face, khaki multi-pocket utility social-worker vest over pale gray collared shirt, dark work trousers, sturdy dark brown walking shoes.",
        "build": "43yo sturdy broad-chested Korean man (172.3cm, 85.1kg), solid dependable build.",
        "idle_style": "Grounded sturdy stance; raises left hand across to gently massage/rub outer right elbow (tennis elbow ache), flexing right forearm, then settles back ready.",
        "walk_style": "Solid, heavy-footed steady march with strong rhythmic contra-lateral arm swing.",
        "attack_style": "Berserker Area-Attack roaring wide sweeping haymaker cleave! (deep wide bull-stance drawing heavy right arm way back with intense Madness-8/10 grit -> thunderous forward stomp -> massive wide full-body sweeping smash with bold wide curved ink shockwave arcs -> heavy grounded follow-through). Pure 180-deg back view heavy upward-forward overhead-arc smash in attack_up.",
        "hit_style": "Grimaces grabbing his flaring outer right elbow (tennis elbow shock) while staggering back.",
        "stun_style": "Heavy wobbly sway rubbing throbbing elbow/head with dizzy ink spirals & stars.",
        "death_style": "Drops stubbornly onto both knees bracing with hands, then topples heavily onto his side.",
    },
    "P006": {
        "outfit": "Thinning silver-gray hair on sides with balding crown, round dark-rimmed glasses, gentle dignified 72yo Korean grandfather face, warm burgundy-maroon knit sweater vest over light cream collared shirt, dark charcoal trousers, comfortable dark loafers.",
        "build": "72yo stocky sturdy elderly Korean man (167.7cm, 82.5kg), solid Vanguard frame.",
        "idle_style": "Calm dignified retiree stance; gently shifts weight slightly off aching foot (gout) while clasping hands softly in front/at sides.",
        "walk_style": "Measured, steady, slightly cautious senior stride with natural contra-lateral arm swing.",
        "attack_style": "Vanguard heavy shoulder-barge & solid double-palm / heavy forearm shove (braced step -> powerful forward heave -> sturdy double-palm push with crisp ink impact arcs -> calm grounded guard). Pure 180-deg back view straight-ahead sturdy shove in attack_up.",
        "hit_style": "Winces lifting tender gouty foot slightly while stumbling back off balance.",
        "stun_style": "Dizzy senior wobble steadying glasses with orbiting ink spirals & stars.",
        "death_style": "Slowly sinks onto knees catching himself on hands, then rests collapsed sideways.",
    },
    "P007": {
        "outfit": "Neat dark black bowl/fringe middle-school haircut, earnest 14yo boy face, dark navy Korean middle-school uniform blazer over crisp white collared shirt and dark tie, dark backpack worn neatly on shoulders, gray-navy uniform slacks, dark sneakers.",
        "build": "14yo lean lanky teenage Korean boy (165.0cm, 53.5kg), agile youthful frame.",
        "idle_style": "Restless cram-school kid stance; hitches backpack straps with thumbs and subtly shifts shoulders (mild scoliosis stiffness), fidgeting alertly.",
        "walk_style": "Lively, bouncy teenage stride with energetic natural contra-lateral arm swing.",
        "attack_style": "Duelist agile rapid lunge-chop / fierce cram-kid double-knuckle dash punch (springy crouch -> fast forward dart -> snappy extended karate-strike / swift fist thrust with energetic ink motion lines -> springy ready stance). Pure 180-deg back view agile upward-forward lunge strike in attack_up.",
        "hit_style": "Arches back wincing (scoliosis twinge) while stumbling back on sneakers.",
        "stun_style": "Wide-eyed dizzy teenager wobbling with loose arms and orbiting ink stars & spirals.",
        "death_style": "Drops to knees clutching back/shoulders, then flops flat onto floor.",
    },
    "P008": {
        "outfit": "Short neat dark brown hair parted slightly, thin round-oval dark glasses, calm composed 47yo Korean woman face, pale sky-blue Seoul city bus driver uniform collared shirt with dark navy necktie and rectangular silver nameplate badge on left chest pocket, dark navy uniform trousers, dark cushioned work shoes.",
        "build": "47yo compact sturdy Korean woman (152.2cm, 59.1kg), grounded reliable driver build.",
        "idle_style": "Steady composed driver posture; subtly rocks heel/arch to ease foot fatigue (plantar fasciitis) while resting hands cleanly.",
        "walk_style": "Firm, brisk, grounded stride with crisp natural contra-lateral arm swing.",
        "attack_style": "Vanguard forceful steering-twist forearm brace & heavy two-handed wheel-turn shove! (solid planted stance -> stepping drive -> powerful forward double-palm push with crisp ink motion arcs -> composed driver guard). Pure 180-deg back view straight-ahead brace-shove in attack_up.",
        "hit_style": "Recoils wincing on tender heel (plantar fasciitis) while keeping balance.",
        "stun_style": "Dazed unsteady wobble raising hand to glasses with orbiting ink spirals & stars.",
        "death_style": "Sinks onto knees bracing herself, then collapses sideways cleanly.",
    },
    "P009": {
        "outfit": "Short curly salt-and-pepper permed gray hair, round dark glasses, resilient 68yo Korean grandmother face, bright muted-orange safety courier zip vest with reflective light-gray shoulder stripes over medium-gray long-sleeve shirt, dark crossbody courier strap & small satchel at hip, dark practical pants, athletic sneakers.",
        "build": "68yo compact energetic Korean woman (156.2cm, 62.1kg), nimble subway courier build.",
        "idle_style": "Alert quick-service veteran stance; leans slightly forward squinting subtly over glasses (early cataract/presbyopia) and adjusts crossbody strap.",
        "walk_style": "Nimble, brisk subway-transfer power-walk with lively energetic contra-lateral arm swing.",
        "attack_style": "Duelist snappy courier lunge-jab & brisk diagonal backhand/arm strike (compact coil -> quick nimble step -> sharp extending forward strike with ink swoosh arc -> alert springy guard). Pure 180-deg back view quick upward-forward strike in attack_up.",
        "hit_style": "Staggers back squinting and shielding glasses with one hand.",
        "stun_style": "Rubs blurry eyes dizzily while wobbling with ink swirls & stars above.",
        "death_style": "Drops to knees clutching satchel strap, then collapses gently sideways.",
    },
    "P010": {
        "outfit": "Thin wispy silver-white hair at temples with balding crown, deeply wrinkled gentle 89yo Korean grandfather face, warm beige-taupe knit cardigan worn over muted brown collared shirt, dark charcoal loose slacks, simple dark slip-on shoes.",
        "build": "89yo frail slender elderly Korean man (166.8cm, 56.9kg), slightly stooped elder posture.",
        "idle_style": "Gentle slightly stooped senior posture; slowly rests right hand behind lower back/lumbar (chronic lower back pain) with quiet sigh, then relaxes arm.",
        "walk_style": "Careful, short-stepped dignified elder walk with natural gentle contra-lateral arm swing.",
        "attack_style": "Scout surprisingly gritty forward jab-poke / stubborn swinging swat (bracing feet -> leaning forward thrust -> crisp forward swat/jab with subtle ink motion arc -> catching breath recovery). Pure 180-deg back view straight-ahead swat in attack_up.",
        "hit_style": "Winces sharply grabbing aching lower back while stumbling slightly.",
        "stun_style": "Trembling dizzy senior sway steadying himself with ink spirals & stars above.",
        "death_style": "Carefully drops onto knees holding lower back, then curls gently down onto floor.",
    },
    "P011": {
        "outfit": "Shoulder-length dark brown wavy bob hair, intense weathered 53yo Korean woman face, slate-blue zip-up driver jacket over muted warm-beige collared shirt, dark charcoal trousers, practical dark shoes.",
        "build": "53yo petite wiry Korean woman (152.0cm, 45.4kg), sharp fiery personal taxi driver bearing.",
        "idle_style": "Sharp impatient driver stance; briefly presses fingertips to right temple with wince (chronic cluster headache), then glares forward.",
        "walk_style": "Brisk, decisive, snappy stride with purposeful contra-lateral arm swing.",
        "attack_style": "Madness-9/10 Duelist fierce rapid lunge-hook / snapping open-palm slap-strike! (intense coiled windup -> sharp sudden dart forward -> fierce whipping cross-strike with crisp ink slash arcs -> defiant guard). Pure 180-deg back view fierce upward-forward strike in attack_up.",
        "hit_style": "Clutches temple in sharp headache recoil while staggering backward.",
        "stun_style": "Squinting tightly gripping forehead while swaying with spinning ink stars.",
        "death_style": "Drops to one knee clutching head, then collapses onto side.",
    },
    "P012": {
        "outfit": "Neatly tied-back low dark ponytail, resolute 46yo Korean woman face with subtle sleepless shadows under eyes, dark charcoal-navy 119 firefighter duty button-up uniform shirt with shoulder epaulettes over dark crew undershirt, dark tactical cargo uniform trousers, heavy black duty boots.",
        "build": "46yo sturdy athletic Korean woman (155.8cm, 63.6kg), commanding firefighter Lieutenant build.",
        "idle_style": "High-alert disciplined fire-commander stance; squared shoulders, subtle tense deep breath and neck roll (chronic insomnia alertness).",
        "walk_style": "Strong, authoritative tactical boot march with crisp disciplined contra-lateral arm swing.",
        "attack_style": "Madness-10/10 Commander Area-Attack explosive wide breach-smash! (deep tactical brace -> charging forward stomp -> heavy sweeping two-fisted/forearm wide shockwave blow with bold curved ink arcs -> disciplined combat guard). Pure 180-deg back view powerful upward-forward breach strike in attack_up.",
        "hit_style": "Tough braced recoil clenching jaw with fists tight.",
        "stun_style": "Haunted sleepless stagger pressing hand to brow, dizzy ink swirls & stars orbiting.",
        "death_style": "Drops stubbornly onto one knee resisting collapse, then falls sideways.",
    },
    "P013": {
        "outfit": "Neat short dark brown hair, warm calm approachable 39yo Korean man face, warm olive-taupe casual buttoned collared jacket over soft cream collared shirt, dark khaki-charcoal chinos, brown casual leather shoes.",
        "build": "39yo solid well-proportioned Korean man (174.4cm, 77.3kg), friendly public elementary school teacher.",
        "idle_style": "Composed warm teacher stance; blinks gently and lightly dabs outer corner of eye with fingertip (mild dry eyes), calm pleasant expression.",
        "walk_style": "Light, upbeat, steady stride with relaxed natural contra-lateral arm swing.",
        "attack_style": "Scout crisp upright disciplinary chop / clean precise straight palm-thrust (neat windup -> measured step -> crisp straight forward strike with tidy ink motion lines -> calm balanced stance). Pure 180-deg back view crisp upward-forward strike in attack_up.",
        "hit_style": "Blinks rapidly shielding eyes while stumbling back off balance.",
        "stun_style": "Flustered polite dizzy sway waving arms gently for balance, ink swirls & stars above.",
        "death_style": "Drops cleanly onto knees, then flops sideways onto the ground.",
    },
    "P014": {
        "outfit": "Messy low dark brown ponytail with loose face-framing strands, tough weary 49yo Korean woman face, faded steel-blue collared mechanic work jacket worn open over heather-gray t-shirt, dark rugged utility work trousers, sturdy black mechanic work boots.",
        "build": "49yo tall lean athletic Korean woman (169.3cm, 58.5kg), agile auto-repair mechanic physique.",
        "idle_style": "Rugged garage mechanic stance; wipes brow/forearm lightly and flexes tough hands with tired sharp eyes (shift-work sleep disorder).",
        "walk_style": "Confident, long-legged athletic garage prowl with strong natural contra-lateral arm swing.",
        "attack_style": "Assassin Rusher lightning-fast heavy torque-hook & lunging wrench-style overhead/horizontal smash! (low predatory coil -> rapid forward dash lunge -> whipping heavy forearm/fist strike with sharp ink speed arc -> agile low assassin stance). Pure 180-deg back view fast upward-forward strike in attack_up.",
        "hit_style": "Gritty tough stagger rubbing jaw/shoulder.",
        "stun_style": "Drowsy swaying stagger blinking hard with dizzy ink spirals & stars.",
        "death_style": "Drops onto hands and knees catching breath, then collapses flat.",
    },
    "P015": {
        "outfit": "Chic dark brown chin-length layered bob hair, poised sharp 42yo Korean woman face, dark charcoal hair-stylist bib apron with pockets worn over muted warm-taupe long-sleeve top, slim dark trousers, sleek black ankle flats.",
        "build": "42yo petite agile Korean woman (155.6cm, 48.5kg), quick graceful salon director build.",
        "idle_style": "Poised salon director stance; tilts head slightly and briefly touches one ear with delicate fingers (chronic tinnitus ringing), then lowers hand gracefully.",
        "walk_style": "Swift, graceful, light-footed sprinter walk with crisp rhythmic contra-lateral arm swing.",
        "attack_style": "Sprinter Madness-8/10 rapid scissor-hand X-slash! (poised quick coil -> blazing dart step forward -> swift twin-finger/open-hand diagonal cross-slash with twin crisp dark ink slash arcs -> sleek poised stance). Pure 180-deg back view swift upward-forward twin-arc slash in attack_up.",
        "hit_style": "Winces covering ringing ear while recoiling lightly backward.",
        "stun_style": "Dizzy swaying covering both ears with comic ink sound-swirls & stars orbiting head.",
        "death_style": "Drops gracefully to knees, then collapses smoothly onto side.",
    },
}


def build_auto_spec(row):
    """Build rich occupation-, role-, age-, madness-, and weakness-specific animation blueprint for P016..P180."""
    cid = row["id"]
    if cid in CURATED:
        return CURATED[cid]

    age = row["age"]
    gender_en = "Korean man" if row["gender"] == "남" else "Korean woman"
    if age <= 10:
        gender_en = "young Korean boy" if row["gender"] == "남" else "young Korean girl"
    elif age <= 18:
        gender_en = "teenage Korean boy" if row["gender"] == "남" else "teenage Korean girl"
    elif age >= 70:
        gender_en = "elderly Korean grandfather" if row["gender"] == "남" else "elderly Korean grandmother"

    occ = row["occupation"]
    weak = row["weakness"]
    role = row["role"]
    atype = row["attack_type"]
    mad = row["madness"]
    econ = row["econ"]
    h_cm = row["height_cm"]
    w_kg = row["weight_kg"]

    bmi = w_kg / max(0.5, (h_cm / 100.0) ** 2)
    body_desc = "slender" if bmi < 19.5 else ("heavyset sturdy" if bmi > 26.5 else "average well-proportioned")
    if age <= 10:
        body_desc = "small childlike (~3.2 heads tall)"

    build = f"{age}yo {body_desc} {gender_en} ({h_cm}cm, {w_kg}kg), occupation: {occ} ({econ})."
    outfit = f"Authentic everyday Seoul attire matching occupation '{occ}', economic tier '{econ}', age {age}, rendered in refined muted watercolor tones and clean charcoal ink lines matching char_profiles_1.png."

    # Weakness-driven idle & hit flavor
    idle_w = "subtle composed breathing and natural posture shift"
    hit_w = "recoiling back with tight pained expression"
    if any(k in weak for k in ["위", "식도", "대장", "소화"]):
        idle_w = "briefly pressing hand to upper chest or stomach with mild discomfort"
        hit_w = "doubling over clutching stomach/chest in sharp recoil"
    elif any(k in weak for k in ["수면", "불면", "피로"]):
        idle_w = "subtle drowsy shoulder droop and light eye-rub/yawn before snapping alert"
        hit_w = "staggering back clutching weary head/temples"
    elif any(k in weak for k in ["두통", "편두통", "이명", "안구", "백내장", "근시"]):
        idle_w = "gently pressing temple or adjusting eyes/ear briefly before refocusing"
        hit_w = "flinching sharply while covering temple/eyes/ear"
    elif any(k in weak for k in ["요통", "디스크", "척추", "관절", "무릎", "오십견", "엘보", "족저", "통풍", "어깨", "손목"]):
        idle_w = "briefly flexing or rubbing aching joint/lower back/shoulder before settling"
        hit_w = "grimacing from joint/back flare-up while stumbling backward"
    elif any(k in weak for k in ["공황", "탈모", "이갈이"]):
        idle_w = "nervous deep breath gripping chest/jaw tensely before exhaling"
        hit_w = "startled high-tension recoil throwing arms out"

    # Role + Madness + Area/Single attack style
    if "Area" in atype or role in ("Berserker", "Juggernaut", "Guardian", "Enforcer", "Commander"):
        atk_core = f"heavy wide sweeping {role} Area-Attack cleave/smash with bold curved dark ink shockwave arcs"
    elif role in ("Assassin", "Sprinter", "Runner"):
        atk_core = f"fast darting {role} lunging slash-punch with sharp streamlined dark ink speed lines"
    elif role in ("Duelist", "Striker", "Fighter", "Brawler"):
        atk_core = f"sharp athletic {role} martial lunge-hook / disciplined power strike with crisp ink motion arc"
    else:
        atk_core = f"tactical agile {role} lunging jab / occupation-inspired swift strike with crisp ink motion lines"

    mad_note = "intense wild frenzied expression (high madness)" if mad >= 8 else ("focused determined expression" if mad >= 5 else "calm composed disciplined expression")

    return {
        "outfit": outfit,
        "build": build,
        "idle_style": f"Character-authentic stance for '{occ}'; {idle_w}.",
        "walk_style": f"Age- and occupation-appropriate gait for {age}yo '{occ}' with 100% natural alternating contra-lateral arm swing in walk_right.",
        "attack_style": f"{atk_core}, {mad_note}, grounded in '{occ}' physicality. Pure 180-deg straight-back upward-forward strike in attack_up.",
        "hit_style": hit_w,
        "stun_style": f"Dazed wobbly stagger matching '{occ}' demeanor with crisp hand-drawn ink spirals and pale-yellow stars orbiting head.",
        "death_style": f"Expressive 4-stage collapse (buckling -> dropping to knees -> falling -> lying flat on floor) fitting {age}yo '{occ}'.",
    }


def main():
    wb = openpyxl.load_workbook(XLSX_PATH, data_only=True)
    ws = wb["BC_Stats_Master_180"]

    # Map ID -> actual folder name under charactors/
    folder_map = {}
    for name in os.listdir(CHAR_DIR):
        m = re.match(r"^(P\d{3})_", name)
        if m and os.path.isdir(os.path.join(CHAR_DIR, name)):
            folder_map[m.group(1)] = name

    bible = []
    for r in range(2, ws.max_row + 1):
        cid = ws.cell(r, 1).value
        if not cid or not str(cid).startswith("P"):
            continue
        cid = str(cid).strip()
        folder = folder_map.get(cid, "")
        folder_path = os.path.join(CHAR_DIR, folder) if folder else ""
        profile_path = os.path.join(folder_path, "profile.png") if folder_path else ""
        has_hires_profile = False
        if profile_path and os.path.exists(profile_path):
            im = Image.open(profile_path)
            # High-res char_profiles_1-style profiles are 402x366 RGBA
            has_hires_profile = (im.size == (402, 366) and im.mode == "RGBA")

        # Find existing labeled png filename (usually <folder>.png, fallback to folder + .png)
        labeled_name = f"{folder}.png" if folder else f"{cid}.png"

        row_data = {
            "id": cid,
            "folder": folder,
            "labeled_file": labeled_name,
            "name": str(ws.cell(r, 2).value or "").strip(),
            "rarity": str(ws.cell(r, 3).value or "").strip(),
            "role": str(ws.cell(r, 4).value or "").strip(),
            "attack_type": str(ws.cell(r, 5).value or "").strip(),
            "target_trait": str(ws.cell(r, 24).value or "").strip(),
            "abilities": str(ws.cell(r, 25).value or "").strip(),
            "age": int(ws.cell(r, 26).value or 30),
            "gender": str(ws.cell(r, 27).value or "").strip(),
            "height_cm": float(ws.cell(r, 28).value or 170.0),
            "weight_kg": float(ws.cell(r, 29).value or 65.0),
            "district": str(ws.cell(r, 30).value or "").strip(),
            "occupation": str(ws.cell(r, 31).value or "").strip(),
            "econ": str(ws.cell(r, 32).value or "").strip(),
            "iq": int(ws.cell(r, 33).value or 100),
            "madness": int(ws.cell(r, 34).value or 5),
            "weakness": str(ws.cell(r, 37).value or "").strip(),
            "has_hires_profile": has_hires_profile,
        }
        row_data["design"] = build_auto_spec(row_data)
        # Clean short weakness tag for labeled sheet header
        short_w = row_data["weakness"].split("(")[0].strip()
        row_data["sheet_title"] = f"{cid}. {row_data['name']} ({row_data['height_cm']}cm, {row_data['weight_kg']}kg, {short_w})"
        bible.append(row_data)

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(bible, f, ensure_ascii=False, indent=2)

    hires_count = sum(1 for x in bible if x["has_hires_profile"])
    print(f"Generated animation bible for {len(bible)} characters -> {OUT_PATH}")
    print(f"High-res char_profiles_1-style profile.png available: {hires_count}/180")
    print("First 15 high-res status:", [(x["id"], x["name"], x["has_hires_profile"]) for x in bible[:15]])


if __name__ == "__main__":
    main()
