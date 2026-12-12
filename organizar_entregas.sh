#!/bin/bash

# ============================================================
# Organizador de entregas
# Renombra PDFs con el formato:
#   T1 Materia Apellido Nombre.pdf
#   E1 Materia Apellido Nombre.pdf
#
# Debe ejecutarse dentro de la carpeta que contiene
# una subcarpeta por alumno.
# ============================================================

echo
echo "=== Organizador de entregas ==="
echo

# Tipo: Tarea o Examen
while true; do
    read -r -p "¿Tarea o examen? [T/E]: " tipo
    tipo=$(echo "$tipo" | tr '[:lower:]' '[:upper:]')

    if [[ "$tipo" == "T" || "$tipo" == "E" ]]; then
        break
    fi

    echo "Escribe solamente T o E."
done

# Número
while true; do
    read -r -p "Número de tarea/examen: " numero

    if [[ "$numero" =~ ^[0-9]+$ ]]; then
        break
    fi

    echo "Escribe un número entero, por ejemplo 1, 2, 3..."
done

# Materia
while true; do
    read -r -p "Materia: " materia

    if [[ -n "$materia" ]]; then
        break
    fi

    echo "La materia no puede quedar vacía."
done

echo
echo "Se crearán archivos con el formato:"
echo "  ${tipo}${numero} ${materia} Apellido Nombre.pdf"
echo

contador=0
omitidos=0

# Recorre todas las subcarpetas
for d in */; do

    # Quita la diagonal final
    carpeta="${d%/}"

    # --------------------------------------------------------
    # Extraer nombre del alumno.
    #
    # Si la carpeta tiene formato tipo:
    #   12345 - Pérez Juan - Entrega
    #
    # toma:
    #   Pérez Juan
    #
    # Si no contiene " - ", usa el nombre completo
    # de la carpeta.
    # --------------------------------------------------------
    if [[ "$carpeta" == *" - "* ]]; then
        alumno=$(echo "$carpeta" | awk -F ' - ' '{print $2}')
    else
        alumno="$carpeta"
    fi

    # Limpieza básica de espacios
    alumno=$(echo "$alumno" | xargs)

    # Busca PDFs directamente dentro de la carpeta del alumno
    pdfs=()
    while IFS= read -r -d '' archivo; do
        pdfs+=("$archivo")
    done < <(find "$d" -maxdepth 1 -type f \( -iname "*.pdf" \) -print0)

    # Si no hay PDF, avisa y continúa
    if [[ ${#pdfs[@]} -eq 0 ]]; then
        echo "⚠ Sin PDF: $carpeta"
        ((omitidos++))
        continue
    fi

    # Si hay varios PDFs, los numera para no perder ninguno
    if [[ ${#pdfs[@]} -eq 1 ]]; then
        destino="${tipo}${numero} ${materia} ${alumno}.pdf"

        if [[ -e "$destino" ]]; then
            echo "⚠ Ya existe: $destino"
            ((omitidos++))
            continue
        fi

        cp "${pdfs[0]}" "$destino"
        echo "✓ $destino"
        ((contador++))

    else
        echo "⚠ ${#pdfs[@]} PDFs encontrados para: $alumno"

        i=1
        for pdf in "${pdfs[@]}"; do
            destino="${tipo}${numero} ${materia} ${alumno} (${i}).pdf"

            if [[ -e "$destino" ]]; then
                echo "  ⚠ Ya existe: $destino"
                ((omitidos++))
            else
                cp "$pdf" "$destino"
                echo "  ✓ $destino"
                ((contador++))
            fi

            ((i++))
        done
    fi
done

echo
echo "=================================="
echo "Listo."
echo "PDFs copiados: $contador"
echo "Omitidos:       $omitidos"
echo "=================================="
echo
