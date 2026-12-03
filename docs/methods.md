# Methods and notation

[← Back to README](../README.md)

The models behind each tool, with the file that implements them. Every equation here is
computed by validated R code (`stats/R/`); the LLM never evaluates any of them.

## 1. Evidence synthesis: Bayesian network meta-analysis (`nma.R`)

Each trial $i$ reports contrasts $y_{ik}$ (treatment $k$ vs the trial's reference) with standard
errors. Random effects, consistency, and a shared-arm covariance $S_i$ within multi-arm trials:

$$
\mathbf{y}_i \sim N\!\left(\boldsymbol{\delta}_i,\; S_i\right), \qquad
\delta_{ik} \sim N\!\left(d_{k} - d_{b_i},\; \tau^2\right), \qquad
\tau \sim \text{Half-Normal}(0.2)
$$

The posterior is exact for each $\tau$, so it is integrated over a grid of $\tau$ values
(quadrature, no MCMC). The prior for a new trial is the predictive distribution
$\theta_{\text{new}} \sim N(d_A - d_B,\; \operatorname{Var}(d_A - d_B) + \tau^2)$.

**Meta-regression** (common interaction): a trial-level covariate $x_i$, centred at $\bar{x}$,
shifts only the active-vs-reference contrasts,
$\delta_{ik} \sim N(d_k - d_{b_i} + \beta (x_i - \bar{x}),\; \tau^2)$.

**Validation by leave-one-trial-out.** Each trial is predicted from the others and scored by the
log predictive density $\log p(y_i \mid y_{-i})$ and the coverage of 95% predictive intervals.

## 2. Design: assurance and its closed form (`design.R`)

The prior is a robust mixture, so a misleading meta-analysis cannot dominate:

$$
\pi(\theta) = w\, N(\mu, \sigma^2) + (1 - w)\, N(0, 1)
$$

**Assurance** is the probability of success averaged over the prior. With a normal estimate and
standard error $\mathrm{SE}(n) = c/\sqrt{n}$, each component's estimate is marginally
$N(m_k,\; s_k^2 + \mathrm{SE}^2)$, so for superiority at one-sided level $\alpha$:

$$
A(n) = \sum_k w_k \, \Phi\!\left( \frac{-z_{1-\alpha}\,\mathrm{SE}(n) - m_k}{\sqrt{s_k^2 + \mathrm{SE}(n)^2}} \right),
\qquad
\lim_{n \to \infty} A(n) = \sum_k w_k\, \Phi\!\left(-\frac{m_k}{s_k}\right)
$$

The limit is the **ceiling**: no sample size gets past it. Under the treatment-regimen estimand the
effect is a linear map of the efficacy effect, $\theta_{\text{TR}} = a + b\,\theta$, from the
discontinuation, retention and rescue model, so $m_k = a + b\mu_k$ and $s_k = |b|\,\sigma_k$.

**Treatment-regimen estimator.** A stratified mean over status $s$ (on treatment, rescued,
discontinued), with the within-stratum variance pooled so that a stratum with one patient still
contributes:

$$
\hat{m} = \sum_s \hat{\pi}_s \bar{y}_s, \qquad
\widehat{\operatorname{Var}}(\hat{m}) = \sum_s \frac{\hat{\pi}_s^2\, \hat{\sigma}^2_{\text{pool}}}{n_s} + \frac{1}{n}\sum_s \hat{\pi}_s (\bar{y}_s - \hat{m})^2
$$

## 3. Longitudinal design (`longitudinal.R`)

**Dose escalation and response.** The steady-state response to dose $D$ follows an Emax curve,
normalised to the maintenance dose, $f(D) = \frac{D/(\mathrm{EC}_{50} + D)}{D_{\max}/(\mathrm{EC}_{50} + D_{\max})}$.
Between dose changes the mean response relaxes to it at first order:

$$
h(t) = f(D_k) + \big(h(t_k) - f(D_k)\big)\, e^{-(t - t_k)/\tau_{\text{on}}}, \qquad t_k \le t < t_{k+1}
$$

**Intercurrent events.** Discontinuation follows a piecewise-constant hazard, higher by a ratio
$r$ during escalation. After stopping, the effect drifts towards a retained fraction $\rho$ with
time constant $\tau_{\text{off}}$. Rescue starts after two consecutive visits at or above 9.5%.

**MMRM.** For monotone missing data the likelihood factorises into sequential regressions of each
visit on the previous ones, which gives the unstructured covariance in closed form; the treatment
effect is then estimated by generalised least squares within each dropout pattern.

**Multiple imputation.** Missing outcomes are imputed $M$ times, from retrieved dropouts (patients
who stopped treatment but stayed in the study) or by jump to reference (Carpenter, Roger and
Kenward 2013), and combined by Rubin's rules:

$$
\bar{Q} = \frac{1}{M}\sum_m \hat{Q}_m, \qquad
T = \bar{U} + \left(1 + \frac{1}{M}\right) B
$$

where $\bar{U}$ is the mean within-imputation variance and $B$ the between-imputation variance.

## 4. Site selection (`sites.R`)

**Enrolment** (Huff model with an outside option). County $c$ has $P_c$ eligible patients, and site
$j$ attracts them with $a_{jc} = e^{-d_{jc}/\lambda}$ ($\lambda$ = catchment). A selected set
$S$ shares each county's patients, with competing trials as a further outside option:

$$
\text{rate}_j = \kappa \sum_c P_c \, \frac{a_{jc}}{1 + \sum_{i \in S} a_{ic} + \gamma\, \text{comp}_c}
$$

**Representativeness.** Site-level deviations in the treatment effect follow a spatial Gaussian
process, $u(s) \sim \mathcal{GP}(0, K)$ with $K(s, s') = \sigma_u^2 e^{-d(s,s')/\ell}$. The trial
estimates the enrolment-weighted average $\sum_j w_j u(s_j)$; the target is the patient-weighted
population average $\sum_c \pi_c u(c)$. The mean squared generalisability error, and the
effective sample size it implies, are

$$
\text{MSE}(S) = \mathbf{w}^\top K_{SS}\, \mathbf{w} - 2\, \mathbf{w}^\top K_{SC}\, \boldsymbol{\pi} + \boldsymbol{\pi}^\top K_{CC}\, \boldsymbol{\pi},
\qquad
n_{\text{eff}} = \frac{4\sigma^2}{\text{MSE} + 4\sigma^2 / N}
$$

**Optimisation.** Greedy maximisation of the scalarised objective
$(1 - \omega)\,\text{rate}/\text{rate}_{\text{ref}} - \omega\, \text{MSE}/\text{MSE}_{\text{ref}}$,
evaluating every candidate exactly at each step, then one pass of one-for-one swaps; sweeping
$\omega$ traces the Pareto front.

**Time to full enrolment** (Poisson–gamma; Anisimov and Fedorov 2007). Site $j$ enrols at rate
$\text{rate}_j G_j$ with $G_j \sim \text{Gamma}(k, k)$ after an activation delay. With cumulative
intensity $m(t)$, the time to the $N$-th patient is sampled exactly, without time stepping:

$$
T_N = m^{-1}(E), \qquad E \sim \text{Gamma}(N, 1)
$$

## 5. Optional mechanistic PK/PD (`optional/pkpd.R`)

Weekly subcutaneous doses into a depot, one-compartment kinetics, an Emax indirect response on
mean glucose $G$, and HbA1c $H$ relaxing to the ADAG relationship $G = 28.7H - 46.7$:

$$
\begin{aligned}
\frac{dA_d}{dt} &= -k_a A_d + \text{doses}, &
\frac{dA_c}{dt} &= k_a A_d - k_e A_c, &
C &= 7 k_e A_c, \\
E &= \frac{C}{\mathrm{EC}_{50} + C}, &
\frac{dG}{dt} &= k_G\big(G_0(1 - I_{\max} E) - G\big), &
\frac{dH}{dt} &= k_H\!\left(\frac{G + 46.7}{28.7} - H\right)
\end{aligned}
$$

$C$ is in dose-equivalent units: at steady state it averages the weekly dose. The response is
linear in $I_{\max}$ once $C(t)$ is fixed, so $I_{\max}$ is calibrated exactly. Solved by fixed-step
fourth-order Runge–Kutta, vectorised over patients, and checked against the exact PK solution
(superposed Bateman functions) and deSolve's `lsoda`.

## 6. Exact tests and multiplicity (`sizing.R`, `multiplicity.R`)

**Exact type I error** for two proportions is computed by enumerating every outcome,
$\alpha(p) = \sum_{x_0, x_1} \mathbb{1}\{\text{reject}\}\, \text{Bin}(x_0; n, p)\, \text{Bin}(x_1; n, p)$,
at a given $p$ and maximised over $p$.

**Graphical multiplicity procedures** (Bretz et al. 2009): weights $w_i$ with $\sum_i w_i \le 1$ and
a transition matrix $G$ with $g_{ii} = 0$ and rows summing to at most 1. The tool checks these
conditions and estimates the familywise error rate by simulation.
