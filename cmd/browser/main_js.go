//go:build js && wasm

package main

import (
	"encoding/json"
	"syscall/js"

	"github.com/logeshkalimuthu/parcelguard/pricing"
)

func main() {
	js.Global().Set("parcelPrice", js.FuncOf(func(_ js.Value, args []js.Value) any {
		var p pricing.Parcel
		if len(args) != 1 || json.Unmarshal([]byte(args[0].String()), &p) != nil {
			return "null"
		}
		q, err := pricing.Price(p)
		if err != nil {
			return "null"
		}
		data, _ := json.Marshal(q)
		return string(data)
	}))
	select {}
}
