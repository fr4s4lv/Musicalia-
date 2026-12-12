"""Musicalia — programma di riconoscimento degli spartiti PDF.

Uso: musicalia-omr <spartito.pdf|immagine> <uscita.musicxml> [letture: 1, 2 o 3] [dpi]
Scrive sullo standard error l'avanzamento di homr ("Merging N files", "Finished ..."),
e alla fine sullo standard output la riga "FATTO <percorso>" oppure "ERRORE <motivo>".
"""
import glob
import os
import shutil
import sys
import tempfile

from correzione import correggi_file


def main():
    if len(sys.argv) < 3:
        print('ERRORE uso: musicalia-omr <spartito.pdf> <uscita.musicxml>', flush=True)
        sys.exit(2)
    entrata, uscita = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    tmp = tempfile.mkdtemp(prefix='musicalia-omr-')
    try:
        est = os.path.splitext(entrata)[1].lower() or '.pdf'
        copia = os.path.join(tmp, 'spartito' + est)
        shutil.copy(entrata, copia)
        from homr import main as homr_main
        import pagine
        import rilettura
        pagine.installa(homr_main)
        rilettura.letture = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3].isdigit() else 1
        rilettura.installa(homr_main)
        if len(sys.argv) > 4 and sys.argv[4].isdigit():
            dpi = max(150, min(450, int(sys.argv[4])))
            rendi = homr_main.render_pdf_to_image
            homr_main.render_pdf_to_image = lambda percorso, *_a, **_k: rendi(percorso, dpi)
        sys.argv = ['homr', copia, '--no-title']
        homr_main.main()
        risultati = sorted(glob.glob(os.path.join(tmp, '*.musicxml')), key=os.path.getsize, reverse=True)
        if not risultati:
            print('ERRORE nessun pentagramma riconosciuto', flush=True)
            sys.exit(1)
        pagine.annota_pagina_singola(risultati[0])  # una sola pagina: allineamento e testi qui
        n = correggi_file(risultati[0], uscita)
        print(f'CORRETTE {n}', flush=True)
        print(f'FATTO {uscita}', flush=True)
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001
        print(f'ERRORE {e}', flush=True)
        sys.exit(1)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    # necessario per PyInstaller con processi figli
    import multiprocessing
    multiprocessing.freeze_support()
    main()
