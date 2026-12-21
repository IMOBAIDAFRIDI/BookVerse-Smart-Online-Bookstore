import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "face"))
import pytest
mp = pytest.importorskip("mediapipe")
from prepare import MAP, MOODS, majority_present


def test_majority_vote_uses_only_the_target_emotion():
    lab = "[{'human-1': {'Anger': True}}, {'human-2': {'Anger': True}}, {'human-4': {'Anger': False}}, {'human-3': {'Contentment': True}}]"
    assert majority_present(lab, "Anger")
    assert not majority_present("[{'human-1': {'Anger': True}}, {'human-4': {'Anger': False}}]", "Anger")  # tie is not a majority


def test_every_mapped_emotion_goes_to_a_known_mood():
    assert set(MAP.values()) == set(MOODS)
    assert "Sexual Lust" not in MAP and "Intoxication/Altered States of Consciousness" not in MAP
