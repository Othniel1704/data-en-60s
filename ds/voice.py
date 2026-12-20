"""Voix off : Edge-TTS (gratuit), ElevenLabs (qualité pro) ou voix manuelle.
Horodatage mot par mot pour les sous-titres karaoké."""
import asyncio
import json
import os
import re
import subprocess


def audio_duration(path):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)],
        capture_output=True, text=True, check=True,
    )
    return float(out.stdout.strip())


async def _edge(text, voice, rate, mp3_path):
    import edge_tts

    words = []
    comm = edge_tts.Communicate(text, voice=voice, rate=rate, boundary="WordBoundary")
    with open(mp3_path, "wb") as f:
        async for chunk in comm.stream():
            if chunk["type"] == "audio":
                f.write(chunk["data"])
            elif chunk["type"] == "WordBoundary":
                start = chunk["offset"] / 1e7
                words.append({"start": start, "end": start + chunk["duration"] / 1e7, "text": chunk["text"]})
    return words


def generate_edge(text, voice, rate, mp3_path, words_path):
    words = asyncio.run(_edge(text, voice, rate, mp3_path))
    if not words:
        raise RuntimeError("Edge-TTS n'a renvoyé aucun horodatage : mets à jour edge-tts (pip install -U edge-tts).")
    # Edge-TTS ne renvoie pas la ponctuation : on la raccroche depuis le texte d'origine
    tokens = re.sub(r"\s+([?!:;»])", r"\1", text).split()
    ti = 0
    for w in words:
        for j in range(ti, min(ti + 4, len(tokens))):
            if re.sub(r"\W", "", tokens[j]).lower().startswith(re.sub(r"\W", "", w["text"]).lower()[:3]):
                w["text"] = tokens[j]
                ti = j + 1
                break
    words_path.write_text(json.dumps(words, ensure_ascii=False, indent=1), encoding="utf-8")
    return words


def generate_elevenlabs(text, voice_id, mp3_path, words_path, model="eleven_multilingual_v2"):
    """Voix off via ElevenLabs avec horodatage mot par mot.

    Nécessite :
      - pip install elevenlabs  (déjà dans requirements.txt)
      - ELEVENLABS_API_KEY dans le fichier .env

    voice_id : ID de la voix (ex: "nPczCjzI2devNBz1zQrb" = Brian,
               ou colle l'ID depuis https://elevenlabs.io/app/voice-library)
    model    : "eleven_multilingual_v2" (qualité max) ou "eleven_turbo_v2_5" (plus rapide)
    """
    from elevenlabs import ElevenLabs
    from elevenlabs.client import ElevenLabs as ElevenLabsClient

    key = os.environ.get("ELEVENLABS_API_KEY")
    if not key:
        raise SystemExit(
            "ELEVENLABS_API_KEY manquante. Ajoute-la dans le fichier .env\n"
            "(compte gratuit sur https://elevenlabs.io — 10 000 caractères/mois offerts)."
        )

    client = ElevenLabsClient(api_key=key)

    # Génération audio + timestamps via l'API Timestamps
    response = client.text_to_speech.convert_with_timestamps(
        voice_id=voice_id,
        text=text,
        model_id=model,
        output_format="mp3_44100_128",
    )

    # Écriture du MP3
    audio_bytes = b"".join(response.audio_chunks) if hasattr(response, "audio_chunks") else response.audio
    with open(mp3_path, "wb") as f:
        f.write(audio_bytes)

    # Conversion des timestamps en format interne (même structure qu'Edge-TTS)
    words = []
    alignment = getattr(response, "alignment", None) or getattr(response, "normalized_alignment", None)
    if alignment and hasattr(alignment, "characters"):
        # Reconstruit les mots depuis les timestamps caractère par caractère
        chars = alignment.characters
        starts = alignment.character_start_times_seconds
        ends = alignment.character_end_times_seconds
        word, ws, we = "", None, None
        for ch, cs, ce in zip(chars, starts, ends):
            if ch == " " or ch == "\n":
                if word.strip():
                    words.append({"start": ws, "end": we, "text": word.strip()})
                word, ws, we = "", None, None
            else:
                if ws is None:
                    ws = cs
                word += ch
                we = ce
        if word.strip():
            words.append({"start": ws, "end": we, "text": word.strip()})
    else:
        # Fallback : répartition uniforme si l'API ne renvoie pas de timestamps
        dur = audio_duration(mp3_path)
        words = even_words(text, dur)
        words_path.write_text(json.dumps(words, ensure_ascii=False, indent=1), encoding="utf-8")
        return words

    if not words:
        raise RuntimeError(
            "ElevenLabs n'a renvoyé aucun horodatage.\n"
            "Vérifie que le modèle supporte les timestamps (eleven_multilingual_v2 ou eleven_turbo_v2_5)."
        )

    words_path.write_text(json.dumps(words, ensure_ascii=False, indent=1), encoding="utf-8")
    return words


def even_words(text, duration):
    """Mode manuel : répartit les mots uniformément (moins précis, mais suffisant)."""
    tokens = re.sub(r"\s+([?!:;»])", r"\1", text).split()
    usable = max(duration - 0.3, 1.0)
    weights = [len(t) + 2 for t in tokens]
    total, t, words = sum(weights), 0.15, []
    for tok, wgt in zip(tokens, weights):
        d = usable * wgt / total
        words.append({"start": t, "end": t + d, "text": tok})
        t += d
    return words


def chunk_words(words, max_words=3, max_chars=22):
    """Regroupe les mots en sous-titres de 1 à 3 mots, coupés à la ponctuation."""
    chunks, cur = [], []
    for i, w in enumerate(words):
        cur.append(w)
        text = " ".join(x["text"] for x in cur)
        nxt = words[i + 1] if i + 1 < len(words) else None
        cut = (
            len(cur) >= max_words
            or len(text) >= max_chars
            or re.search(r"[.,!?;:]$", w["text"])
            or (nxt and nxt["start"] - w["end"] > 0.35)
            or nxt is None
        )
        if cut:
            chunks.append({"start": cur[0]["start"], "end": cur[-1]["end"], "text": text, "words": list(cur)})
            cur = []
    # chaque sous-titre reste affiché jusqu'au suivant
    for a, b in zip(chunks, chunks[1:]):
        a["end"] = max(a["end"], min(b["start"], a["end"] + 0.6))
    return chunks
