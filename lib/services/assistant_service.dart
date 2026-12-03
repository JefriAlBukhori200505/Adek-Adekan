import '../core/fare_calculator.dart';
import '../core/formatters.dart';
import '../models/enums.dart';

/// Antarmuka asisten. Untuk AI sungguhan, buat implementasi yang memanggil
/// API di server (jangan menaruh API key di dalam aplikasi).
abstract class AssistantService {
  Future<String> reply(String message);
}

/// Asisten berbasis kata kunci untuk pertanyaan umum MOJEK.
class RuleBasedAssistant implements AssistantService {
  const RuleBasedAssistant();

  @override
  Future<String> reply(String message) async {
    await Future<void>.delayed(const Duration(milliseconds: 450));

    final text = message.toLowerCase();
    bool has(List<String> keys) => keys.any(text.contains);

    if (has(['tarif', 'harga', 'biaya', 'ongkos'])) {
      final reg = ServiceType.regular;
      final pri = ServiceType.priority;
      return 'Tarif dihitung dari jarak. MOJEK ${reg.label} mulai '
          '${formatRupiah(reg.baseFare)} + ${formatRupiah(reg.perKm)}/km, '
          '${pri.label} mulai ${formatRupiah(pri.baseFare)} + '
          '${formatRupiah(pri.perKm)}/km. Isi NIM di profil untuk diskon '
          'mahasiswa ${(FareCalculator.studentDiscountRate * 100).round()}%.';
    }
    if (has(['batal', 'cancel'])) {
      return 'Kamu bisa membatalkan pesanan selama driver belum menjemputmu. '
          'Buka pesanan aktif, lalu pilih "Batalkan Pesanan" dan sebutkan alasannya.';
    }
    if (has(['diskon', 'promo', 'nim'])) {
      return 'Diskon mahasiswa berlaku otomatis bila NIM sudah diisi di '
          'Profil → Edit Profil.';
    }
    if (has(['bayar', 'pembayaran', 'tunai', 'wallet'])) {
      return 'Saat ini tersedia pembayaran tunai ke driver. E-wallet masih '
          'berupa simulasi dan belum memindahkan uang sungguhan.';
    }
    if (has(['driver', 'jemput', 'lama', 'lokasi'])) {
      return 'Setelah driver menerima, kamu bisa memantau posisinya di peta '
          'dan mengirim pesan lewat tombol chat di halaman perjalanan.';
    }
    if (has(['aman', 'darurat', 'sos', 'keselamatan'])) {
      return 'Saat perjalanan berlangsung, tombol darurat di halaman '
          'perjalanan membantu menyalin detail perjalananmu untuk dibagikan. '
          'Dalam keadaan darurat segera hubungi 112.';
    }
    if (has(['halo', 'hai', 'hi', 'pagi', 'siang', 'sore', 'malam'])) {
      return 'Halo! Aku bisa bantu soal tarif, pembayaran, pembatalan, dan '
          'keselamatan. Mau tanya apa?';
    }

    return 'Maaf, aku belum paham pertanyaan itu. Coba tanya soal tarif, '
        'pembatalan, pembayaran, diskon, atau keselamatan.';
  }
}
