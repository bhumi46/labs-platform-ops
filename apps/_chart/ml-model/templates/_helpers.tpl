{{/*
_helpers.tpl — Reusable template snippets
==========================================
In Helm, templates starting with _ are "partials" — they don't render
to a K8s resource, they just define reusable blocks.

Think of these like shell functions you source before your main script.
*/}}

{{/* Standard labels applied to every resource */}}
{{- define "ml-model.labels" -}}
app.kubernetes.io/name: {{ .Values.app.name }}
app.kubernetes.io/managed-by: helm
app.kubernetes.io/part-of: mlops
team: {{ .Values.app.team }}
{{- end }}

{{/* Selector labels — used in Deployment.spec.selector and Service.spec.selector */}}
{{- define "ml-model.selectorLabels" -}}
app.kubernetes.io/name: {{ .Values.app.name }}
{{- end }}

{{/* Full image reference: repository:tag */}}
{{- define "ml-model.image" -}}
{{ .Values.image.repository }}:{{ .Values.image.tag }}
{{- end }}
