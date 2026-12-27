package pricing

import "testing"

func TestBounds(t *testing.T) {
	for _, bad := range []Parcel{{"BLR", -1, "standard"}, {"BLR", 30001, "express"}, {"XXX", 1, "express"}, {"DEL", 1, "free"}} {
		if _, err := Price(bad); err == nil {
			t.Errorf("accepted %+v", bad)
		}
	}
}
func TestAllWeights(t *testing.T) {
	for _, to := range []string{"BLR", "HYD", "DEL", "BOM"} {
		for _, service := range []string{"standard", "express"} {
			prev := 0
			for g := 1; g <= 30000; g++ {
				q, err := Price(Parcel{to, g, service})
				if err != nil || q.Total != q.Base+q.Weight+q.Express+q.Tax || q.Total < prev || (g%500 != 1 && prev != q.Total) || (g%500 == 1 && prev == q.Total) {
					t.Fatalf("%s %s %dg %+v", to, service, g, q)
				}
				prev = q.Total
			}
		}
	}
}
