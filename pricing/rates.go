// Package pricing is shared by the HTTP service and the offline browser demo.
package pricing

import "errors"

type Parcel struct {
	To      string `json:"to"`
	Grams   int    `json:"grams"`
	Service string `json:"service"`
}

type Quote struct {
	Base    int `json:"basePaise"`
	Weight  int `json:"weightPaise"`
	Express int `json:"expressPaise"`
	Tax     int `json:"taxPaise"`
	Total   int `json:"totalPaise"`
	Days    int `json:"days"`
}
type lane struct{ base, step, days int }

var routes = map[string]lane{
	"BLR": {4500, 1200, 2}, "HYD": {5800, 1500, 3},
	"BOM": {7200, 1800, 4}, "DEL": {9500, 2200, 5},
}

// Price uses integer paise. The first 500 g is included. Tax is an illustrative
// 18% rounded once on the subtotal. These are demonstration rates.
func Price(p Parcel) (Quote, error) {
	r, ok := routes[p.To]
	if !ok || p.Grams < 1 || p.Grams > 30000 || (p.Service != "standard" && p.Service != "express") {
		return Quote{}, errors.New("choose a listed destination, 1–30000 grams and standard or express")
	}
	q := Quote{Base: r.base, Weight: (p.Grams - 1) / 500 * r.step, Days: r.days}
	if p.Service == "express" {
		q.Express = 5500
		q.Days = (q.Days + 1) / 2
	}
	subtotal := q.Base + q.Weight + q.Express
	q.Tax = (subtotal*18 + 50) / 100
	q.Total = subtotal + q.Tax
	return q, nil
}
