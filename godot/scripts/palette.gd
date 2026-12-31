# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Palette
extends RefCounted
## All colours at one place. Amber is the brand, ice is only for what you point at or select.

const VOID := Color("050b0c")
const PANEL := Color(0.016, 0.036, 0.040, 1.0)
const LINE := Color("24383b")
const BRAND := Color("ffb02e")
const ACCENT := Color("8feeff")
const TEXT := Color("eef3ee")
const DIM := Color("9db0b0")
const WARN := Color("ff7a59")

# Chosen so that people who are colour blind for red or green can tell them apart too.
const CLASSES: Array[Color] = [
	Color("505d5f"), # other
	Color("d0411a"), # video
	Color("fcea73"), # images
	Color("95a94e"), # audio
	Color("683c15"), # archives
	Color("42c6ad"), # code
	Color("f9f9e4"), # documents
	Color("c66392"), # disk images
	Color("529cdf"), # programs
]


static func class_colour(index: int) -> Color:
	return CLASSES[index] if index >= 0 and index < CLASSES.size() else CLASSES[0]


static func shader_colours() -> PackedColorArray:
	return PackedColorArray(CLASSES)
