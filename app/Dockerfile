# Aplicación de referencia del experimento: un servidor HTTP estático mínimo.
# Su contenido es irrelevante para la evaluación; lo relevante es que su resumen criptográfico
# sea estable y que exista una variante con contenido distinto para el escenario A1.
FROM busybox:1.37-musl@sha256:5cec3fc171c87218698e85a52af7087de727372aae264a787b8112901a5b0092

# VARIANTE distingue la imagen legítima de la sustituta que emplea el ataque A1 (reescritura de etiqueta).
ARG VARIANTE=legitima
RUN mkdir -p /www && printf 'framework-integridad-cicd · variante=%s\n' "$VARIANTE" > /www/index.html

USER 65534:65534
EXPOSE 8080
ENTRYPOINT ["httpd", "-f", "-v", "-p", "8080", "-h", "/www"]
