package route

// Apoios hipotéticos da rota provisória (docs/rota/README.md, seção 2.3 e
// decisão 0027): cenário para as telas e os testes terem o que mostrar.
// Nenhum nome é de estabelecimento real e nenhum tem telefone. Saem antes de
// produção, começando pelos de saúde.

// Tipos de apoio (coluna pois.kind).
const (
	KindWater   = "water"
	KindFood    = "food"
	KindLodging = "lodging"
	KindSupport = "support"
	KindHazard  = "hazard"
	KindHealth  = "health"
)

// cityOffsetDeg é o deslocamento dos apoios em volta do ponto de carimbo
// (~110 m), para não ficarem um em cima do outro no mapa.
const cityOffsetDeg = 0.001

const (
	descApproximate = "Local aproximado, ainda não conferido."
	descHealth      = "Local aproximado. Em emergência, ligue 192."
	descHazard      = "Use o acostamento, de frente para os carros."
)

// HypotheticalPOI é um apoio hipotético a gravar.
type HypotheticalPOI struct {
	Kind        string
	Name        string
	Description string
}

// CityPOI é um apoio hipotético em volta do ponto de carimbo de uma cidade,
// deslocado DLat e DLon graus.
type CityPOI struct {
	HypotheticalPOI
	DLat float64
	DLon float64
}

// PathPOI é um apoio hipotético em cima da linha, na fração Fraction da
// etapa: no metro start_m + Fraction × (end_m − start_m).
type PathPOI struct {
	HypotheticalPOI
	Fraction float64
}

// CityPOIs são os 4 apoios de cada cidade: água ao norte, comida ao sul,
// pouso a leste e saúde a oeste.
var CityPOIs = []CityPOI{
	{HypotheticalPOI{KindWater, "Água no centro", descApproximate}, cityOffsetDeg, 0},
	{HypotheticalPOI{KindFood, "Comida no centro", descApproximate}, -cityOffsetDeg, 0},
	{HypotheticalPOI{KindLodging, "Pouso no centro", descApproximate}, 0, cityOffsetDeg},
	{HypotheticalPOI{KindHealth, "Atendimento de saúde", descHealth}, 0, -cityOffsetDeg},
}

// PathPOIs são os 4 apoios de cada etapa, pelo caminho.
var PathPOIs = []PathPOI{
	{HypotheticalPOI{KindWater, "Água no caminho", descApproximate}, 1.0 / 4},
	{HypotheticalPOI{KindHazard, "Trecho de rodovia", descHazard}, 2.0 / 5},
	{HypotheticalPOI{KindSupport, "Ponto de apoio", descApproximate}, 1.0 / 2},
	{HypotheticalPOI{KindFood, "Comida no caminho", descApproximate}, 3.0 / 4},
}

// PathMeter é o metro da rota de um apoio na fração f da etapa.
func PathMeter(s Stage, f float64) float64 {
	return float64(s.StartM) + f*float64(s.EndM-s.StartM)
}
