package action

import (
	"testing"

	lua "github.com/yuin/gopher-lua"
	"github.com/zyedidia/micro/v2/internal/buffer"
	"github.com/zyedidia/micro/v2/internal/config"
	"github.com/zyedidia/micro/v2/internal/display"
	ulua "github.com/zyedidia/micro/v2/internal/lua"
)

type motionTestWindow struct{ display.BWindow }

func (motionTestWindow) Relocate() bool { return true }

func TestPilotMotionBindings(t *testing.T) {
	ulua.L = lua.NewState()
	defer ulua.L.Close()
	config.InitRuntimeFiles(false)
	config.InitGlobalSettings()
	config.GlobalSettings["backup"] = false
	config.GlobalSettings["fastdirty"] = true

	b := buffer.NewBufferFromString("aa bb\n\n  cc dd\n  \n\nlast", "", buffer.BTDefault)
	h := newBufPane(b, motionTestWindow{}, nil)
	start := buffer.Loc{X: 5, Y: 2}
	cases := []struct {
		plain, shift string
		want         buffer.Loc
	}{
		{"Left", "ShiftLeft", buffer.Loc{X: 4, Y: 2}},
		{"Right", "ShiftRight", buffer.Loc{X: 6, Y: 2}},
		{"CtrlLeft", "CtrlShiftLeft", buffer.Loc{X: 2, Y: 2}},
		{"CtrlRight", "CtrlShiftRight", buffer.Loc{X: 7, Y: 2}},
		{"CtrlUp", "CtrlShiftUp", buffer.Loc{Y: 1}},
		{"CtrlDown", "CtrlShiftDown", buffer.Loc{Y: 4}},
		{"Home", "ShiftHome", buffer.Loc{Y: 2}},
		{"End", "ShiftEnd", buffer.Loc{X: 7, Y: 2}},
		{"CtrlHome", "CtrlShiftHome", b.Start()},
		{"CtrlEnd", "CtrlShiftEnd", b.End()},
	}
	for _, tc := range cases {
		for _, key := range []string{tc.plain, tc.shift} {
			t.Run(key, func(t *testing.T) {
				h.Cursor.Loc = start
				h.Cursor.ResetSelection()
				action := BufKeyActions[DefaultBindings("buffer")[key]]
				if action == nil || !action(h) || h.Cursor.Loc != tc.want {
					t.Fatalf("motion target: got %v, want %v", h.Cursor.Loc, tc.want)
				}
				if key == tc.shift {
					if !h.Cursor.HasSelection() || h.Cursor.OrigSelection[0] != start {
						t.Fatal("Shift movement did not preserve the starting anchor")
					}
					h.MotionBufferEnd()
					if h.Cursor.OrigSelection[0] != start || !h.Cursor.HasSelection() {
						t.Fatal("plain movement lost the existing anchor")
					}
				} else if h.Cursor.HasSelection() {
					t.Fatal("plain motion unexpectedly created a selection")
				}
			})
		}
	}
}
