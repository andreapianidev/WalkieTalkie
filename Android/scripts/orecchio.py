#!/usr/bin/env python3
"""Il classificatore dell'app (assets/yamnet.tflite) sul Mac, per VoiceHuntLiveTest: LiteRT per la JVM non c'e'.

Legge da stdin finestre di 15600 float a 16 kHz e risponde una riga con quanto somigliano a una voce, 0...1.

    uv run --python 3.12 --with ai-edge-litert --with numpy scripts/orecchio.py
"""
import sys
from pathlib import Path

import numpy as np
from ai_edge_litert.interpreter import Interpreter

WINDOW = 15_600
model = Interpreter(str(Path(__file__).resolve().parent.parent / "app/src/main/assets/yamnet.tflite"), num_threads=1)
model.allocate_tensors()
audio, scores = model.get_input_details()[0]["index"], model.get_output_details()[0]["index"]
while len(window := sys.stdin.buffer.read(WINDOW * 4)) == WINDOW * 4:
    model.set_tensor(audio, np.frombuffer(window, "<f4"))
    model.invoke()
    print(model.get_tensor(scores)[0][0], flush=True)
