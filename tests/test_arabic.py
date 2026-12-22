"""Arabic: heard, answered, approved and spoken like English."""

from ultron import ultron_voice
from ultron.server import assistant_tools
from ultron.server import ultron_brain as brain
from ultron.ultron_desktop import _HALLUCINATION, _STOP, _WAKE_PREFIX, is_echo


def test_arabic_text_gets_the_arabic_voice():
    voice = ultron_voice._voice_for
    assert voice("الساعة الآن الثالثة.") == "ar-SA-HamedNeural"
    assert voice("فتحت Chrome يا سيدي.", accent="ar-EG") == "ar-EG-ShakirNeural"
    assert voice("It is three o'clock.") == ultron_voice.VOICE
    assert voice("You have one new email from محمد.") == ultron_voice.VOICE
    assert voice("नमस्ते सर") == ultron_voice.HINDI_VOICE


def test_wake_word_and_stop_words():
    for said in (
        "ألترون، كم الساعة؟",
        "يا الترون كم الساعة؟",
        "Ultron, كم الساعة؟",
        "ألطرون كم الساعة؟",
        "أل ترون كم الساعة؟",
    ):
        assert _WAKE_PREFIX.sub("", said).strip() == "كم الساعة؟"
    assert _STOP.match("توقف.") and not _STOP.match("توقف الموسيقى")
    assert _HALLUCINATION.match("اشتركوا في القناة")
    assert not _HALLUCINATION.match("شكرا على المساعدة")


def test_only_a_clear_arabic_yes_approves():
    for yes in (
        "نعم",
        "نعم.",
        "أرسلها",
        "نعم، أرسلها",
        "موافق من فضلك",
        "نعم يا سيدي",
        "نَعَم",
        "ارسلها الآن",
    ):
        assert brain._says_yes(yes), yes
    for other in (
        "لا",
        "لا ترسلها",
        "نعم ولكن غيّر العنوان",
        "نعم لا ترسلها",
        "كم الساعة؟",
    ):
        assert not brain._says_yes(other), other
    assert brain._says_no("لا، شكرا") and brain._says_no("إلغاء")
    assert brain._says_no("ألغِ") and brain._says_no("ألغِها")
    assert not brain._says_no("لاحقا")


def test_draft_is_read_back_in_the_users_language():
    draft = {"to": "a@example.com", "subject": "Hi", "body": "Hello"}
    assert "أرسل" in brain._announce(draft, "اكتب رسالة")
    assert "Say send" in brain._announce(draft, "write an email")


def test_own_arabic_voice_is_echo():
    said = "الطقس اليوم في دبي مشمس ودرجة الحرارة ثلاثون."
    assert is_echo("الطقس اليوم في دبي مشمس", [said])
    assert not is_echo("افتح المتصفح من فضلك", [said])
    assistant_tools._SAID.clear()
    assistant_tools.remember_said(said)
    assert assistant_tools.is_own_echo("الطقس اليوم في دبي مشمس")
    assert not assistant_tools.is_own_echo("ما هو موعد الاجتماع القادم غدا")
    assistant_tools._SAID.clear()


def test_window_language_reaches_the_desktop_listener(monkeypatch):
    import types

    from fastapi import FastAPI
    from fastapi.testclient import TestClient

    from ultron import ultron_desktop as desktop

    app = FastAPI()
    app.include_router(brain.ultron_router)
    client = TestClient(app, base_url="http://127.0.0.1:8000")
    monkeypatch.setitem(brain._LANGUAGE, "now", "")
    monkeypatch.setitem(brain._LANGUAGE, "accent", "")
    events = "/v1/ultron/events?client="
    assert client.get(events + "desktop").json()["language"] == ""
    client.get(events + "hud&language=ar-EG")
    client.get(events + "hud&language=xx")  # ignored
    reported = client.get(events + "desktop").json()
    lang = reported["language"]
    assert (lang, reported["accent"]) == ("ar", "ar-EG")

    saved = []
    monkeypatch.setattr(desktop, "save_settings", lambda s: saved.append(dict(s)))
    ears = desktop.Ears(types.SimpleNamespace(s=dict(desktop._DEFAULTS)))
    ears.set_language("")  # window not open yet: keep the saved choice
    assert not ears.restart.is_set()
    ears.set_language(lang)
    assert ears.restart.is_set() and saved[-1]["language"] == "ar"
    ears.set_accent(reported["accent"])
    assert saved[-1]["accent"] == "ar-EG"
