package route

import (
	"fmt"
	"math"
)

// ElevationSampleM é de quantos em quantos metros a linha da etapa é
// amostrada para as altitudes. Amostrar tira o ruído da altitude do GPS,
// que somaria subida que não existe (docs/rota/README.md, seção 4.3).
const ElevationSampleM = 100

// Stage é uma etapa pronta para gravar.
type Stage struct {
	Number    int
	StartTown string
	EndTown   string
	StartM    int
	EndM      int
	AscentM   int
	MinAltM   int
	MaxAltM   int
	Note      *string
}

// ElevationStats calcula, a partir das altitudes amostradas ao longo da
// etapa, a subida acumulada (a soma das subidas entre amostras seguidas) e as
// altitudes mínima e máxima, em metros inteiros.
func ElevationStats(samples []float64) (ascent, minAlt, maxAlt int) {
	if len(samples) == 0 {
		return 0, 0, 0
	}
	lo, hi := samples[0], samples[0]
	var up float64
	for i := 1; i < len(samples); i++ {
		if d := samples[i] - samples[i-1]; d > 0 {
			up += d
		}
		lo = math.Min(lo, samples[i])
		hi = math.Max(hi, samples[i])
	}
	return int(math.Round(up)), int(math.Round(lo)), int(math.Round(hi))
}

// CheckStagesCover confere que as etapas cobrem a linha inteira, sem buraco
// nem sobra: a primeira começa no 0, cada uma começa onde a anterior termina,
// a última termina em lengthM e nenhuma tem tamanho zero ou negativo.
func CheckStagesCover(stages []Stage, lengthM int) error {
	if len(stages) == 0 {
		return fmt.Errorf("etapas: nenhuma etapa")
	}
	next := 0
	for _, s := range stages {
		if s.StartM != next {
			return fmt.Errorf("etapas: a etapa %d começa no metro %d, esperado %d", s.Number, s.StartM, next)
		}
		if s.EndM <= s.StartM {
			return fmt.Errorf("etapas: a etapa %d (%s → %s) termina no metro %d, antes de começar (%d); "+
				"os pontos de carimbo estão fora da ordem da linha", s.Number, s.StartTown, s.EndTown, s.EndM, s.StartM)
		}
		next = s.EndM
	}
	if next != lengthM {
		return fmt.Errorf("etapas: a última termina no metro %d, mas a linha tem %d", next, lengthM)
	}
	return nil
}
