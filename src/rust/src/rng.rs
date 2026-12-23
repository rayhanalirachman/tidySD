//! R's default random numbers (Mersenne-Twister, inversion, rejection), so a
//! search in Rust draws what `set.seed(1)` would give it in R.
use crate::val::{fma, NA};

#[derive(Clone)]
pub struct Rng {
    mt: [u32; 624],
    at: usize,
}

impl Rng {
    /// `set.seed(seed)`
    pub fn new(seed: u32) -> Rng {
        let next = |s: u32| s.wrapping_mul(69069).wrapping_add(1);
        let mut s = seed;
        for _ in 0..51 {
            s = next(s); // 50 to scramble, one for the position it overwrites
        }
        let mut mt = [0; 624];
        for m in mt.iter_mut() {
            s = next(s);
            *m = s;
        }
        Rng { mt, at: 624 }
    }
    pub fn unif(&mut self) -> f64 {
        if self.at >= 624 {
            for k in 0..624 {
                let y = (self.mt[k] & 0x8000_0000) | (self.mt[(k + 1) % 624] & 0x7fff_ffff);
                self.mt[k] = self.mt[(k + 397) % 624] ^ (y >> 1) ^ if y & 1 == 1 { 0x9908_b0df } else { 0 };
            }
            self.at = 0;
        }
        let mut y = self.mt[self.at];
        self.at += 1;
        y ^= y >> 11;
        y ^= (y << 7) & 0x9d2c_5680;
        y ^= (y << 15) & 0xefc6_0000;
        y ^= y >> 18;
        (y as f64 * 2.3283064365386963e-10).clamp(2.328306437080797e-10, 1.0 - 2.328306437080797e-10)
    }
    pub fn skip(&mut self, n: usize) {
        for _ in 0..n {
            self.unif();
        }
    }
    /// `rnorm(1)`
    pub fn norm(&mut self) -> f64 {
        const BIG: f64 = 134217728.0;
        let u = (BIG * self.unif()).trunc() + self.unif();
        qnorm(u / BIG)
    }
    /// 0..n in random order: `sample(n) - 1`
    pub fn perm(&mut self, mut n: usize) -> Vec<usize> {
        let mut x: Vec<usize> = (0..n).collect();
        let mut out = Vec::with_capacity(n);
        while n > 0 {
            let bits = (n as f64).log2().ceil() as u32;
            let j = loop {
                let mut v: u64 = 0;
                for _ in 0..=bits / 16 {
                    v = 65536 * v + (self.unif() * 65536.0).floor() as u64;
                }
                v &= (1u64 << bits) - 1;
                if (v as usize) < n {
                    break v as usize;
                }
            };
            out.push(x[j]);
            n -= 1;
            x[j] = x[n];
        }
        out
    }
    /// one of 0..p.len(), with probabilities proportional to `p`: `sample.int(n, 1, prob = p) - 1`
    pub fn pick(&mut self, mut p: Vec<f64>) -> usize {
        let sum: f64 = p.iter().sum();
        p.iter_mut().for_each(|x| *x /= sum);
        let mut ix: Vec<usize> = (0..p.len()).collect();
        revsort(&mut p, &mut ix);
        let u = self.unif();
        let mut acc = 0.0;
        for (q, i) in p.iter().zip(&ix) {
            acc += q;
            if u <= acc {
                return *i;
            }
        }
        ix[ix.len() - 1]
    }
}

/// R's `revsort()`: a heapsort into descending order (not stable, so it has to be this one)
fn revsort(a: &mut [f64], ib: &mut [usize]) {
    let n = a.len();
    if n <= 1 {
        return;
    }
    let (mut l, mut ir) = ((n >> 1) + 1, n);
    loop {
        let (ra, ii);
        if l > 1 {
            l -= 1;
            (ra, ii) = (a[l - 1], ib[l - 1]);
        } else {
            (ra, ii) = (a[ir - 1], ib[ir - 1]);
            a[ir - 1] = a[0];
            ib[ir - 1] = ib[0];
            ir -= 1;
            if ir == 1 {
                a[0] = ra;
                ib[0] = ii;
                return;
            }
        }
        let (mut i, mut j) = (l, l << 1);
        while j <= ir {
            if j < ir && a[j - 1] > a[j] {
                j += 1;
            }
            if ra > a[j - 1] {
                a[i - 1] = a[j - 1];
                ib[i - 1] = ib[j - 1];
                i = j;
                j += i;
            } else {
                j = ir + 1;
            }
        }
        a[i - 1] = ra;
        ib[i - 1] = ii;
    }
}

/// Quantile of the standard normal (Wichura's AS 241, as in R)
fn qnorm(p: f64) -> f64 {
    if !(p > 0.0 && p < 1.0) {
        return NA;
    }
    let poly = |c: &[f64], r: f64| c.iter().fold(0.0, |a, c| fma(a, r, *c));
    let q = p - 0.5;
    if q.abs() <= 0.425 {
        let r = fma(-q, q, 0.180625);
        return q * poly(&[2509.0809287301226727, 33430.575583588128105, 67265.770927008700853, 45921.953931549871457,
                          13731.693765509461125, 1971.5909503065514427, 133.14166789178437745, 3.387132872796366608], r)
            / poly(&[5226.495278852545925, 28729.085735721942674, 39307.89580009271061, 21213.794301586595867,
                     5394.1960214247511077, 687.1870074920579083, 42.313330701600911252, 1.0], r);
    }
    let r = (-(if q < 0.0 { p } else { 0.5 - p + 0.5 }).ln()).sqrt();
    let v = if r <= 5.0 {
        let r = r - 1.6;
        poly(&[7.7454501427834140764e-4, 0.0227238449892691845833, 0.24178072517745061177, 1.27045825245236838258,
               3.64784832476320460504, 5.7694972214606914055, 4.6303378461565452959, 1.42343711074968357734], r)
            / poly(&[1.05075007164441684324e-9, 5.475938084995344946e-4, 0.0151986665636164571966, 0.14810397642748007459,
                     0.68976733498510000455, 1.6763848301838038494, 2.05319162663775882187, 1.0], r)
    } else {
        let r = r - 5.0;
        poly(&[2.01033439929228813265e-7, 2.71155556874348757815e-5, 0.0012426609473880784381, 0.026532189526576123093,
               0.29656057182850489123, 1.7848265399172913358, 5.4637849111641143699, 6.6579046435011037772], r)
            / poly(&[2.04426310338993978564e-15, 1.4215117583164458887e-7, 1.8463183175100546818e-5, 7.868691311456132591e-4,
                     0.0148753612908506148525, 0.13692988092273580531, 0.59983220655588793769, 1.0], r)
    };
    if q < 0.0 { -v } else { v }
}

#[cfg(test)]
mod tests {
    use super::Rng;
    /// R: set.seed(1); runif(2); rnorm(2); sample(5) - 1; sample(40)[1:5] - 1;
    /// sample.int(4, 1, prob = c(.2, .4, .3, .1)); rnorm(3); sample.int(9, 1, prob = c(1, 1, 1, 2, 2, 2, 1, 1, 1))
    #[test]
    fn draws_what_r_draws() {
        let near = |a: f64, b: f64| assert!((a - b).abs() < 1e-12, "{a} {b}");
        let mut r = Rng::new(1);
        near(r.unif(), 0.2655086631421);
        near(r.unif(), 0.3721238996368);
        near(r.norm(), 0.1836433242221);
        near(r.norm(), -0.8356286124100);
        assert_eq!(r.perm(5), [2, 1, 3, 0, 4]);
        assert_eq!(r.perm(40)[..5], [32, 20, 38, 9, 6]);
        assert_eq!(r.pick(vec![0.2, 0.4, 0.3, 0.1]), 3);
        near(r.norm(), -0.5428882550103);
        near(r.norm(), -0.4333103174568);
        near(r.norm(), -0.6494716467962);
        assert_eq!(r.pick(vec![1., 1., 1., 2., 2., 2., 1., 1., 1.]), 1);
    }
}
