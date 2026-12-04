package route

import "math"

// SimplifyToleranceM é a tolerância da simplificação da linha, em metros
// (docs/rota/README.md, seção 4.1).
const SimplifyToleranceM = 2

// Simplify escolhe os pontos que ficam na linha pelo Douglas-Peucker em 3D:
// um ponto sai se estiver a menos de tol metros do segmento entre os pontos
// que ficam, contando a altitude. xs e ys são coordenadas numa projeção em
// metros e zs as altitudes. Devolve os índices dos pontos que ficam, em
// ordem, sempre com o primeiro e o último.
//
// O ST_Simplify do PostGIS só olha X e Y: numa rua reta que sobe e desce, ele
// tiraria os pontos do alto do morro e a subida da etapa sumiria. Por isso a
// altitude entra na distância.
func Simplify(xs, ys, zs []float64, tol float64) []int {
	n := len(xs)
	if n <= 2 {
		keep := make([]int, n)
		for i := range keep {
			keep[i] = i
		}
		return keep
	}

	kept := make([]bool, n)
	kept[0], kept[n-1] = true, true
	// Pilha de trechos [a, b] em vez de recursão: o GPX tem milhares de
	// pontos.
	type span struct{ a, b int }
	stack := []span{{0, n - 1}}
	for len(stack) > 0 {
		s := stack[len(stack)-1]
		stack = stack[:len(stack)-1]
		farthest, maxDist := -1, tol
		for i := s.a + 1; i < s.b; i++ {
			d := segmentDistance3D(
				xs[i], ys[i], zs[i],
				xs[s.a], ys[s.a], zs[s.a],
				xs[s.b], ys[s.b], zs[s.b],
			)
			if d > maxDist {
				farthest, maxDist = i, d
			}
		}
		if farthest >= 0 {
			kept[farthest] = true
			stack = append(stack, span{s.a, farthest}, span{farthest, s.b})
		}
	}

	var keep []int
	for i, k := range kept {
		if k {
			keep = append(keep, i)
		}
	}
	return keep
}

// segmentDistance3D é a distância do ponto P ao segmento AB, em 3D.
func segmentDistance3D(px, py, pz, ax, ay, az, bx, by, bz float64) float64 {
	dx, dy, dz := bx-ax, by-ay, bz-az
	lenSq := dx*dx + dy*dy + dz*dz
	t := 0.0
	if lenSq > 0 {
		t = ((px-ax)*dx + (py-ay)*dy + (pz-az)*dz) / lenSq
		t = math.Max(0, math.Min(1, t))
	}
	cx, cy, cz := ax+t*dx, ay+t*dy, az+t*dz
	return math.Sqrt((px-cx)*(px-cx) + (py-cy)*(py-cy) + (pz-cz)*(pz-cz))
}
