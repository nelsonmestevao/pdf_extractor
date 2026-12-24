# Call overhead

Times small calls and compares a file path with a binary. Each table covers one file.
The suite uses a tiny PDF, an invoice, a copy of the invoice with a password and a book.

- **How much time does a small job take?** `extract_metadata/2` opens the file without laying
  out a page. `extract_page_info/3` reads the size of the first page. Neither job times the
  work of opening the file on its own.
- **File path or binary?** Compare `extract_text/3` with `extract_text_from_binary/3`. Both read
  the first page. The suite reads the binary from disk before the clock starts. Each call
  copies it into Python.
- **What does a password cost?** Compare the same row in the two invoice tables. Both files
  hold the same text, but only the plain one packs its objects into compressed streams.
  The gap cannot tell you how much time decryption alone takes.
- **How much time does the server add?** `extract_metadata/2` checks the options and sends
  a request to an idle server. The "no server" job calls the internal module directly.
  Subtract the "no server" median from the `extract_metadata/2` median. The gap includes
  the option checks and the trip to the server and back. Neither job waits behind other calls.

Pythonx compiles the Python code once and reuses it across calls.

These numbers come from one machine at one point in time. The end of the page says
[how they were measured](#how-this-was-measured), and the [overview](overview.md) explains how to
read them. The [full HTML report](benchmarks/overhead/index.html) has a page with more graphs for
every scenario.

## Results



### tiny file (1 page, 1 KB)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2, no server</td>
    <td style="white-space: nowrap; text-align: right">1.69 K</td>
    <td style="white-space: nowrap; text-align: right">591.85 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;43.57%</td>
    <td style="white-space: nowrap; text-align: right">489.76 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">1667.21 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">8423</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2</td>
    <td style="white-space: nowrap; text-align: right">1.30 K</td>
    <td style="white-space: nowrap; text-align: right">769.94 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;34.56%</td>
    <td style="white-space: nowrap; text-align: right">724.40 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">1680.01 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">6474</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">1.00 K</td>
    <td style="white-space: nowrap; text-align: right">995.81 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;28.68%</td>
    <td style="white-space: nowrap; text-align: right">932.68 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">2048.08 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">5008</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text_from_binary/3</td>
    <td style="white-space: nowrap; text-align: right">0.45 K</td>
    <td style="white-space: nowrap; text-align: right">2220.48 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;21.28%</td>
    <td style="white-space: nowrap; text-align: right">2115.21 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">3903.03 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">2248</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3 (file path)</td>
    <td style="white-space: nowrap; text-align: right">0.41 K</td>
    <td style="white-space: nowrap; text-align: right">2441.90 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;23.14%</td>
    <td style="white-space: nowrap; text-align: right">2330.48 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">4275.02 &micro;s</td>
    <td style="white-space: nowrap; text-align: right">2044</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_metadata/2, no server</td>
    <td style="white-space: nowrap;text-align: right">1.69 K</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2</td>
    <td style="white-space: nowrap; text-align: right">1.30 K</td>
    <td style="white-space: nowrap; text-align: right">1.3x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">1.00 K</td>
    <td style="white-space: nowrap; text-align: right">1.68x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text_from_binary/3</td>
    <td style="white-space: nowrap; text-align: right">0.45 K</td>
    <td style="white-space: nowrap; text-align: right">3.75x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3 (file path)</td>
    <td style="white-space: nowrap; text-align: right">0.41 K</td>
    <td style="white-space: nowrap; text-align: right">4.13x</td>
  </tr>

</table>


<iframe src="benchmarks/overhead/index_tiny_file__1_page__1_kb__comparison.html" title="Graphs for tiny file (1 page, 1 KB)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/overhead/index_tiny_file__1_page__1_kb__comparison.html)


### invoice (2 pages, 40 KB)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2, no server</td>
    <td style="white-space: nowrap; text-align: right">263.34</td>
    <td style="white-space: nowrap; text-align: right">3.80 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;10.92%</td>
    <td style="white-space: nowrap; text-align: right">3.71 ms</td>
    <td style="white-space: nowrap; text-align: right">5.24 ms</td>
    <td style="white-space: nowrap; text-align: right">1316</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2</td>
    <td style="white-space: nowrap; text-align: right">235.41</td>
    <td style="white-space: nowrap; text-align: right">4.25 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;14.19%</td>
    <td style="white-space: nowrap; text-align: right">4.11 ms</td>
    <td style="white-space: nowrap; text-align: right">6.09 ms</td>
    <td style="white-space: nowrap; text-align: right">1176</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">206.05</td>
    <td style="white-space: nowrap; text-align: right">4.85 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;16.78%</td>
    <td style="white-space: nowrap; text-align: right">4.71 ms</td>
    <td style="white-space: nowrap; text-align: right">7.47 ms</td>
    <td style="white-space: nowrap; text-align: right">1029</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text_from_binary/3</td>
    <td style="white-space: nowrap; text-align: right">32.16</td>
    <td style="white-space: nowrap; text-align: right">31.09 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;10.36%</td>
    <td style="white-space: nowrap; text-align: right">30.46 ms</td>
    <td style="white-space: nowrap; text-align: right">46.38 ms</td>
    <td style="white-space: nowrap; text-align: right">161</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3 (file path)</td>
    <td style="white-space: nowrap; text-align: right">31.61</td>
    <td style="white-space: nowrap; text-align: right">31.64 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.63%</td>
    <td style="white-space: nowrap; text-align: right">31.15 ms</td>
    <td style="white-space: nowrap; text-align: right">47.75 ms</td>
    <td style="white-space: nowrap; text-align: right">159</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_metadata/2, no server</td>
    <td style="white-space: nowrap;text-align: right">263.34</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2</td>
    <td style="white-space: nowrap; text-align: right">235.41</td>
    <td style="white-space: nowrap; text-align: right">1.12x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">206.05</td>
    <td style="white-space: nowrap; text-align: right">1.28x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text_from_binary/3</td>
    <td style="white-space: nowrap; text-align: right">32.16</td>
    <td style="white-space: nowrap; text-align: right">8.19x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3 (file path)</td>
    <td style="white-space: nowrap; text-align: right">31.61</td>
    <td style="white-space: nowrap; text-align: right">8.33x</td>
  </tr>

</table>


<iframe src="benchmarks/overhead/index_invoice__2_pages__40_kb__comparison.html" title="Graphs for invoice (2 pages, 40 KB)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/overhead/index_invoice__2_pages__40_kb__comparison.html)


### encrypted invoice (2 pages, 45 KB)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2, no server</td>
    <td style="white-space: nowrap; text-align: right">383.85</td>
    <td style="white-space: nowrap; text-align: right">2.61 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;18.17%</td>
    <td style="white-space: nowrap; text-align: right">2.47 ms</td>
    <td style="white-space: nowrap; text-align: right">4.22 ms</td>
    <td style="white-space: nowrap; text-align: right">1917</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2</td>
    <td style="white-space: nowrap; text-align: right">342.76</td>
    <td style="white-space: nowrap; text-align: right">2.92 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;21.83%</td>
    <td style="white-space: nowrap; text-align: right">2.78 ms</td>
    <td style="white-space: nowrap; text-align: right">4.98 ms</td>
    <td style="white-space: nowrap; text-align: right">1711</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">336.41</td>
    <td style="white-space: nowrap; text-align: right">2.97 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;19.18%</td>
    <td style="white-space: nowrap; text-align: right">2.79 ms</td>
    <td style="white-space: nowrap; text-align: right">5.08 ms</td>
    <td style="white-space: nowrap; text-align: right">1680</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text_from_binary/3</td>
    <td style="white-space: nowrap; text-align: right">32.23</td>
    <td style="white-space: nowrap; text-align: right">31.03 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.26%</td>
    <td style="white-space: nowrap; text-align: right">30.80 ms</td>
    <td style="white-space: nowrap; text-align: right">43.41 ms</td>
    <td style="white-space: nowrap; text-align: right">162</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3 (file path)</td>
    <td style="white-space: nowrap; text-align: right">31.29</td>
    <td style="white-space: nowrap; text-align: right">31.96 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;11.55%</td>
    <td style="white-space: nowrap; text-align: right">31.20 ms</td>
    <td style="white-space: nowrap; text-align: right">46.28 ms</td>
    <td style="white-space: nowrap; text-align: right">157</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_metadata/2, no server</td>
    <td style="white-space: nowrap;text-align: right">383.85</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2</td>
    <td style="white-space: nowrap; text-align: right">342.76</td>
    <td style="white-space: nowrap; text-align: right">1.12x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">336.41</td>
    <td style="white-space: nowrap; text-align: right">1.14x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text_from_binary/3</td>
    <td style="white-space: nowrap; text-align: right">32.23</td>
    <td style="white-space: nowrap; text-align: right">11.91x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3 (file path)</td>
    <td style="white-space: nowrap; text-align: right">31.29</td>
    <td style="white-space: nowrap; text-align: right">12.27x</td>
  </tr>

</table>


<iframe src="benchmarks/overhead/index_encrypted_invoice__2_pages__45_kb__comparison.html" title="Graphs for encrypted invoice (2 pages, 45 KB)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/overhead/index_encrypted_invoice__2_pages__45_kb__comparison.html)


### book (17 pages, 4 MB)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2</td>
    <td style="white-space: nowrap; text-align: right">165.03</td>
    <td style="white-space: nowrap; text-align: right">6.06 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;15.01%</td>
    <td style="white-space: nowrap; text-align: right">5.88 ms</td>
    <td style="white-space: nowrap; text-align: right">8.56 ms</td>
    <td style="white-space: nowrap; text-align: right">825</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2, no server</td>
    <td style="white-space: nowrap; text-align: right">155.31</td>
    <td style="white-space: nowrap; text-align: right">6.44 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;16.84%</td>
    <td style="white-space: nowrap; text-align: right">6.21 ms</td>
    <td style="white-space: nowrap; text-align: right">9.96 ms</td>
    <td style="white-space: nowrap; text-align: right">776</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">131.38</td>
    <td style="white-space: nowrap; text-align: right">7.61 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;16.74%</td>
    <td style="white-space: nowrap; text-align: right">7.44 ms</td>
    <td style="white-space: nowrap; text-align: right">11.01 ms</td>
    <td style="white-space: nowrap; text-align: right">657</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3 (file path)</td>
    <td style="white-space: nowrap; text-align: right">85.18</td>
    <td style="white-space: nowrap; text-align: right">11.74 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;15.67%</td>
    <td style="white-space: nowrap; text-align: right">11.42 ms</td>
    <td style="white-space: nowrap; text-align: right">17.13 ms</td>
    <td style="white-space: nowrap; text-align: right">426</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text_from_binary/3</td>
    <td style="white-space: nowrap; text-align: right">80.50</td>
    <td style="white-space: nowrap; text-align: right">12.42 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;18.06%</td>
    <td style="white-space: nowrap; text-align: right">12.01 ms</td>
    <td style="white-space: nowrap; text-align: right">21.90 ms</td>
    <td style="white-space: nowrap; text-align: right">403</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">extract_metadata/2</td>
    <td style="white-space: nowrap;text-align: right">165.03</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_metadata/2, no server</td>
    <td style="white-space: nowrap; text-align: right">155.31</td>
    <td style="white-space: nowrap; text-align: right">1.06x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">131.38</td>
    <td style="white-space: nowrap; text-align: right">1.26x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3 (file path)</td>
    <td style="white-space: nowrap; text-align: right">85.18</td>
    <td style="white-space: nowrap; text-align: right">1.94x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text_from_binary/3</td>
    <td style="white-space: nowrap; text-align: right">80.50</td>
    <td style="white-space: nowrap; text-align: right">2.05x</td>
  </tr>

</table>


<iframe src="benchmarks/overhead/index_book__17_pages__4_mb__comparison.html" title="Graphs for book (17 pages, 4 MB)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/overhead/index_book__17_pages__4_mb__comparison.html)



## How this was measured

| | |
| --- | --- |
| Date | 2026-12-24 03:17 UTC |
| Commit | f7d59b7 |
| Machine | AMD Ryzen 5 3600X 6-Core Processor, 8 cores, 23.47 GB memory |
| System | Linux 6.18.66 |
| Elixir | 1.20.5 on Erlang/OTP 29.2 |
| Python | 3.15.3 |
| pdfplumber | 0.11.11 |
| Mode | full |
| Run times | 2 s of warmup and 5 s of measurement per scenario, 2 min 21 s in total |
| Load | 4.77 at the start and 6.17 at the end (1-minute average) |