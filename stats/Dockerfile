# Validated statistics service. Base pinned by digest; versioned rocker images
# install CRAN packages from a dated Posit Package Manager snapshot, so package
# versions are fixed too. To match Roche's stack, swap the base for
# ghcr.io/pharmaverse/docker_pharmaverse (amd64 only, several GB).
FROM rocker/r-ver:4.5.2@sha256:fd4ccdd3a4a6f7ef805e2daeee2a0fe3bf126bc231f36351223baecf5a595a4c

RUN apt-get update \
 && apt-get install -y --no-install-recommends libsodium-dev zlib1g-dev \
 && rm -rf /var/lib/apt/lists/* \
 && install2.r --error --skipinstalled --ncpus -1 plumber testthat \
 && rm -rf /tmp/downloaded_packages

WORKDIR /app
COPY R/ R/
COPY tests/ tests/
COPY plumber.R .

# Unit tests run at build time: an image whose tools fail their checks is never produced.
RUN Rscript -e 'source("R/tools.R"); testthat::test_dir("tests/testthat", stop_on_failure = TRUE)'

RUN useradd --system --no-create-home stats
USER stats
EXPOSE 8000
CMD ["Rscript", "-e", "plumber::pr_run(plumber::pr('/app/plumber.R'), host = '0.0.0.0', port = 8000, docs = FALSE)"]
