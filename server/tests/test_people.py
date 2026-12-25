import json

import pytest

from lode import people

A, B, C = "a" * 64, "b" * 64, "c" * 64


def serve(monkeypatch, listed, halo):
    answers = {"list": listed.encode(), "halo": json.dumps(halo).encode()}
    monkeypatch.setattr(people, "_get", answers.__getitem__)


def test_joins_the_list_and_its_halo(monkeypatch):
    serve(monkeypatch, f"{A}\n{B}\n", {C: 2, B: 5})
    assert people.load("list", "halo") == {A, B, C}


def test_leaves_out_what_is_not_a_key(monkeypatch):
    serve(monkeypatch, f"{A}\n\nnot a key\n", {"0x": 2})
    assert people.load("list", "halo") == {A}


def test_an_empty_answer_is_an_error(monkeypatch):
    serve(monkeypatch, "", {})
    with pytest.raises(RuntimeError):
        people.load("list", "halo")
