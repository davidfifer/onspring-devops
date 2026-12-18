ARG NGINX_VERSION
FROM nginx:${NGINX_VERSION}

COPY index.html /usr/share/nginx/html/index.html
