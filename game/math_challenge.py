"""Kinderfreundliche Rechenaufgaben für Turbo-Boosts und Rennleitung."""

from __future__ import annotations

import random
import time
import uuid

from .state import MathPromptState


def generate_math_prompt(difficulty: str = "easy", target_player: int = 0) -> MathPromptState:
    """Erstellt eine passende Rechenaufgabe mit 4 Antwortmöglichkeiten."""
    if difficulty == "hard":
        op = random.choice(["+", "-", "*"])
        if op == "*":
            a, b = random.randint(2, 9), random.randint(2, 9)
            ans = a * b
            q = f"{a} × {b} = ?"
        elif op == "+":
            a, b = random.randint(10, 45), random.randint(5, 35)
            ans = a + b
            q = f"{a} + {b} = ?"
        else:
            a = random.randint(20, 60)
            b = random.randint(5, a - 1)
            ans = a - b
            q = f"{a} − {b} = ?"
    elif difficulty == "medium":
        op = random.choice(["+", "-"])
        if op == "+":
            a, b = random.randint(4, 15), random.randint(3, 15)
            ans = a + b
            q = f"{a} + {b} = ?"
        else:
            a = random.randint(8, 25)
            b = random.randint(2, a - 1)
            ans = a - b
            q = f"{a} − {b} = ?"
    else:
        # easy (für jüngere Kinder)
        op = random.choice(["+", "-"])
        if op == "+":
            a, b = random.randint(1, 6), random.randint(1, 6)
            ans = a + b
            q = f"{a} + {b} = ?"
        else:
            a = random.randint(4, 10)
            b = random.randint(1, a - 1)
            ans = a - b
            q = f"{a} − {b} = ?"

    choices = {ans}
    while len(choices) < 4:
        offset = random.choice([-3, -2, -1, 1, 2, 3, 4])
        candidate = ans + offset
        if candidate >= 0:
            choices.add(candidate)

    choice_list = list(choices)
    random.shuffle(choice_list)

    return MathPromptState(
        question_id=uuid.uuid4().hex[:8],
        question=q,
        answer=ans,
        choices=choice_list,
        active=True,
        target_player=target_player,
        created_at=time.monotonic(),
    )
