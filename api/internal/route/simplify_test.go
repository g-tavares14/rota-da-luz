package route

import "testing"

func TestSimplifyKeepsBendsAndClimbs(t *testing.T) {
	// Reta de 0 a 100 m (a cada 10 m), plana até 50 m e subindo 30 m até o
	// fim, depois uma curva de 90° com 1 m de desvio em 150 m.
	var xs, ys, zs []float64
	for i := 0; i <= 10; i++ {
		xs, ys = append(xs, float64(i*10)), append(ys, 0)
		z := 0.0
		if i > 5 {
			z = float64(i-5) * 6
		}
		zs = append(zs, z)
	}
	for i := 1; i <= 10; i++ {
		xs, ys, zs = append(xs, 100), append(ys, float64(i*10)), append(zs, 30)
	}
	ys[15]++ // desvio abaixo da tolerância: sai

	keep := Simplify(xs, ys, zs, SimplifyToleranceM)
	want := []int{0, 5, 10, 20}
	if len(keep) != len(want) {
		t.Fatalf("ficaram %v, esperado %v", keep, want)
	}
	for i := range want {
		if keep[i] != want[i] {
			t.Fatalf("ficaram %v, esperado %v", keep, want)
		}
	}
}

func TestSimplifyShortLines(t *testing.T) {
	if keep := Simplify([]float64{0, 1}, []float64{0, 0}, []float64{0, 0}, 2); len(keep) != 2 {
		t.Errorf("linha de 2 pontos: %v", keep)
	}
	// Pontos repetidos (segmento de tamanho zero) não quebram a conta.
	if keep := Simplify([]float64{0, 0, 0}, []float64{0, 5, 0}, []float64{0, 0, 0}, 2); len(keep) != 3 {
		t.Errorf("volta ao mesmo ponto: %v", keep)
	}
}
