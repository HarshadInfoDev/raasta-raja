class_name PersonPalette
extends RefCounted
## Colours people wear and have. Data only.

const SKIN: Array[Color] = [Color("c68e6a"), Color("b67d58"), Color("a56d49"), Color("96603f"), Color("85523a"), Color("744531"), Color("643a29"), Color("b98463")]
const HAIR: Array[Color] = [Color("2a211e"), Color("241d1b"), Color("30241d"), Color("3a2a20"), Color("282323")]
const GREY_HAIR: Array[Color] = [Color("8d8885"), Color("6c6764")]
const LEATHER: Array[Color] = [Color("3b2a22"), Color("2a2524"), Color("6b4429"), Color("54382a")]

## Per look: a list of outfits. Keys: top, bottom, accent, extra, shoe (shoe is optional).
const OUTFITS := {
	"shirt": [
		{"top": "dfe6ee", "bottom": "39404f"}, {"top": "8fb0cf", "bottom": "3a3632"}, {"top": "e9dcc3", "bottom": "4c4034"},
		{"top": "b9cdb7", "bottom": "3d4148"}, {"top": "c98f8a", "bottom": "35383f"}, {"top": "6f86a8", "bottom": "8a7c66"}, {"top": "efe9df", "bottom": "6d6250"}],
	"kurta": [
		{"top": "f1e9da", "bottom": "f2eee6", "accent": "b98a3c"}, {"top": "d9a441", "bottom": "f0ebe0", "accent": "8c3b22"}, {"top": "7fa3b5", "bottom": "efebe3", "accent": "f0e6cf"},
		{"top": "9c4a3a", "bottom": "eee7d8", "accent": "e2bb62"}, {"top": "a9b98d", "bottom": "f1ede2", "accent": "5a6b3b"}, {"top": "4f5f86", "bottom": "ece7dc", "accent": "d8c07a"}],
	"salwar": [
		{"top": "1f8a8a", "bottom": "e8b23c", "accent": "efc04e"}, {"top": "b83a6a", "bottom": "f0dfc6", "accent": "f2d9a0"}, {"top": "e8873a", "bottom": "7a2948", "accent": "9c2f58"},
		{"top": "5b7f3c", "bottom": "f1e6cc", "accent": "f0cf6a"}, {"top": "7a5aa0", "bottom": "ead9ec", "accent": "e6c3dc"}, {"top": "f0e2c8", "bottom": "b0412f", "accent": "c64f38"}],
	"sari": [
		{"bottom": "b3243f", "top": "2f6b4a", "accent": "e2b04a"}, {"bottom": "1f6f7c", "top": "b9476b", "accent": "e6bd5c"}, {"bottom": "e3a72f", "top": "8a2340", "accent": "a1284a"},
		{"bottom": "6d3b86", "top": "d99a35", "accent": "e8c26a"}, {"bottom": "3f7d4e", "top": "b83e2f", "accent": "e3b755"}, {"bottom": "e7d9c0", "top": "8c2b2f", "accent": "a8352f"}, {"bottom": "d9657e", "top": "553a74", "accent": "f0d08a"}],
	"student": [
		{"top": "e9b23e", "bottom": "3f5679", "accent": "2f6d70", "extra": "355f8c"}, {"top": "d9d6cd", "bottom": "34486a", "accent": "c9553e", "extra": "7a3b4e"},
		{"top": "5fa098", "bottom": "3b4a63", "accent": "f0dcae", "extra": "45484f"}, {"top": "cf5f66", "bottom": "4a6488", "accent": "f3e6d2", "extra": "3d6a55"}, {"top": "6c7fb8", "bottom": "2f3b52", "accent": "f1c15a", "extra": "a85a34"}],
	"driver": [
		{"top": "a98f5f", "bottom": "7a653f"}, {"top": "b39a6b", "bottom": "4d4436"}, {"top": "a08a5c", "bottom": "3c3d42"}, {"top": "b8a176", "bottom": "85704a"}],
}
const HELMETS: Array = [["2b2f77", "f2a71b"], ["f0ece2", "2b2f77"], ["2a2c31", "c9ccd1"], ["a8322c", "f0ece2"], ["2f6d70", "f2e3bd"]]
