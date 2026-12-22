## Service Configuration

WildFly and its `standalone.xml`/`module.xml` configuration are gone — the PIC-SURE API is served
by the `gateway`, `pic-sure-operations-service`, and `pic-sure-hpds-query-service` containers.
Eight service env files are rendered by `../template-renderer`. Six carry a stack segment:
`templates/{gateway,operations,query}.env.tftpl` upload to `configs/{gateway,operations,query}/<target_stack>/`,
`templates/{hpds-auth,hpds-open}.env.tftpl` to `configs/hpds/<target_stack>/`, and
`templates/visualization.env.tftpl` to `configs/pic-sure-visualization/<target_stack>/`. Two do not:
`templates/picsure-dictionary.env.tftpl` uploads to `configs/picsure-dictionary/picsure-dictionary.env`
and `templates/logging.env.tftpl` to `configs/pic-sure-logging/logging.env`, so every stack's deploy
pulls the same file. The `.tftpl` under `templates/` is the file to edit; the rendered `.env` in
S3 is a build artifact, not a source file.

One `LOGGING_API_KEY` serves every stack. The Render PIC-SURE Configuration job renders it into the
logging, gateway, operations, visualization and dictionary env files. `psama.env` is not rendered:
Upload PSAMA Configuration adds the key to it before uploading.

`configs/pic-sure-frontend/bdc.env` is not rendered here. It is uploaded by hand through the
Upload PIC-SURE-Frontend Configuration job, and like `configuration.json` beside it, one copy
serves every stack. It carries `LOGGING_API_KEY` too, so a key rotation has to update it.

This directory holds the remaining Terraform-rendered config templates: the httpd vhosts
(`httpd-vhosts-{bdc,aim-ahead}.conf`), frontend settings (`picsureui_settings.json`,
`banner_config.json`), and HPDS logging/env examples.
