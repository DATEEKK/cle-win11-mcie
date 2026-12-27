// Essai seulement (branche essai-transfert) : la racine d'un disque ajoutee a la main, par le moteur de MCIE-Transfert
using System; using System.Collections.Generic;
namespace Mcie
{
    static class EssaiRacine
    {
        static void Main(string[] a)
        {
            Fs.Privileges();
            var e = Analyse.Perso(a[0], a[1], a[2]);
            var t = new Transfert(new List<Element> { e }, Conflit.LesDeux, a[1], a[2], a[3]);
            t.Executer();
            Console.WriteLine("De=" + e.Sources[0].De + " Vers=" + e.Vers + " STATUT=" + t.Statut + " COPIES=" + t.Copies + " ERREURS=" + t.Erreurs + " " + string.Join(" | ", t.PremieresErreurs));
        }
    }
}
